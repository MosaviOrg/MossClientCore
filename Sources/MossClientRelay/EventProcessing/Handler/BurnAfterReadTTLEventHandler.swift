//
//  BurnAfterReadTTLEventHandler.swift
//  MossClientRelay
//

import MossClientDB
import Combine
import Foundation
import MossNostrKit

class BurnAfterReadTTLEventHandler: RelayEventHandlerProtocol {
    weak var delegate: (any RelayEventHandlerDelegate)?
    var eventListener: AnyCancellable?
    var keyPair: KeyPair

    var chatMetadataOpr: ChatMetadataOpr {
        return ChatMetadataOpr.shared
    }

    private var myPubkey: String {
        self.keyPair.publicKeyHex
    }

    required init(keyPair: KeyPair) {
        self.keyPair = keyPair
    }

    func startHandler() {
        eventListener = eventPublisher.burnAfterReadTTLEventSubscribeEvents
            .sink(receiveValue: { [weak self] data in
                relayEventHandlerQueue.async(group: relayEventHandlerGroup) { [weak self] in
                    try? self?.handleEvent(data: data)
                }
            })
    }
    func handleEvent(data: RelayEventPublisherData) throws {
        let event = data.event
        guard let event = event as? BurnAfterReadTTLEvent else {
            return
        }

        let chatType = getChatType(event)
        if chatType == .group {
            // The group burn-after-read setting has been removed from events and is now managed by the server.
            return
        }

        guard isDisappearingEvent(event), let chatId = getChatId(event, type: chatType) else {
            return
        }

        // Get the value of the a tag.
        guard let coordinates = event.replaceableEventCoordinates() else {
            return
        }
        let verifyId = coordinates.value

        let plaintext = try decryptedContent(event, type: chatType)
        // Verify createdAt.
        guard self.delegate?.createdAtVerify(id: verifyId, createdAt: event.createdAt, data: "") == true else {
            return
        }

        // Get the chat metadata.
        let chatMetadata = chatMetadataOpr.find(id: chatId)
        if let barCreatedAt = chatMetadata?.barCreatedAt, barCreatedAt > event.createdAt {
            // Ignore if event.createdAt is earlier than the local data.
            return
        }
        if let barCreatedAt = chatMetadata?.barCreatedAt, let barEventId = chatMetadata?.barEventId, barCreatedAt == event.createdAt, barEventId > event.id {
            // Ignore if the times are equal but event.id is smaller than the local data.
            return
        }
        // Update the chat metadata.
        let content = try plaintext.parse(to: BurnAfterReadTTLContent.self)
        let entity = ChatMetadataEntity(
            chatId: chatId,
            event: event,
            content: content
        )
        try chatMetadataOpr.upsertForBARTTL(entity, isNotify: data.from != .historyTask)

        let settingsOpr = SettingsOpr.shared
        if event.pubkey == myPubkey {
            // Event sent by me
            // Update sinceOfCommonSubSend
            try? settingsOpr.upsertSince(name: .sinceOfCommonSubSend, value: Int(event.createdAt))
        } else {
            // Event sent by someone else
            // Update sinceOfCommonSubReceive
            try? settingsOpr.upsertSince(name: .sinceOfCommonSubReceive, value: Int(event.createdAt))
        }
    }

    private func decryptedContent(_ event: BurnAfterReadTTLEvent, type: ChatType) throws -> String {
        switch type {
        case .group:
            if let genPubkey = event.firstValueForTagName(.pubkey), let genkey = GroupKeyOpr.shared.find(pubkey: genPubkey), let genKey = KeyPair(privateKeyHex: genkey.privkey) {
                // Group decryption uses the genkey.
                let plaintext = try event.decryptedContent(using: genKey)
                return plaintext
            } else {
                throw RelayEventHandlerError.unsupportedEvent
            }
        case .dm:
            // Direct message decryption uses my keyPair.
            let plaintext = try event.decryptedContent(using: self.keyPair)
            return plaintext
        case .channel, .team:
            throw RelayEventHandlerError.unsupportedEvent
        }
    }

    private func getChatId(_ event: BurnAfterReadTTLEvent, type: ChatType) -> String? {
        switch type {
        case .dm:
            if event.pubkey == myPubkey {
                return event.firstValueForTagName(.pubkey)
            } else {
                return event.pubkey
            }
        case .channel:
            break
        case .group:
            return event.firstValueForTagName(.identifier)
        case .team:
            return nil
        }
        return nil
    }

    /// Whether the l tag contains the burn-after-read label.
    private func isDisappearingEvent(_ event: BurnAfterReadTTLEvent) -> Bool {
        return event.firstValueForTagName(.label) == RelayEventConstants.burnAfterReadLabel
    }

    /// The third value of the l tag; defaults to dm if absent.
    private func getChatType(_ event: BurnAfterReadTTLEvent) -> ChatType {
        let labelTag = event.tags.first(where: { $0.name == TagName.label.rawValue })
        let type = labelTag?.otherParameters.first
        if type == ChatType.group.desc {
            return .group
        } else {
            return .dm
        }
    }
}
