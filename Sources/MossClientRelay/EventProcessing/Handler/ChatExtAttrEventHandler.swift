//
//  ChatExtAttrEventHandler.swift
//  MossClientRelay
//

import MossClientDB
import Combine
import Foundation
import MossNostrKit

/// Handles contact extended attribute events; every 39302 event is processed here,
/// including events sent by me and events sent by others.
/// Events sent by SendChatExtAttr.swift are received through the chatExtAttrSubscribeEvents subscription and handled here.
class ChatExtAttrEventHandler: RelayEventHandlerProtocol {
    weak var delegate: (any RelayEventHandlerDelegate)?
    var eventListener: AnyCancellable?

    var keyPair: KeyPair

    required init(keyPair: KeyPair) {
        self.keyPair = keyPair
    }

    func startHandler() {
        eventListener = eventPublisher.chatExtAttrSubscribeEvents
            .sink(receiveValue: { [weak self] event in
                guard let self else {
                    return
                }
                handlerEvents(data: event)
            })
    }

    func handlerEvents(data: RelayEventPublisherData) {
        let event = data.event
        guard let event = event as? ChatExtAttrEvent else { return }
        relayEventHandlerQueue.async(group: relayEventHandlerGroup) { [weak self] in
            guard let self else {
                return
            }

            handlerSentEvents(event: event, from: data.from)

            let settingsOpr = SettingsOpr.shared
            if event.pubkey == self.myPubkey {
                // Event sent by me
                // Update sinceOfCommonSubSend
                try? settingsOpr.upsertSince(name: .sinceOfCommonSubSend, value: Int(event.createdAt))
            } else {
                // Event sent by someone else
                // Update sinceOfCommonSubReceive
                try? settingsOpr.upsertSince(name: .sinceOfCommonSubReceive, value: Int(event.createdAt))
            }
        }
    }

    // MARK: - Private Methods
    private var myPubkey: String {
        self.keyPair.publicKeyHex
    }
    private var userMetadataOpr: UserMetadataOpr {
        return UserMetadataOpr.shared
    }

    /// Event sent by me.
    private func handlerSentEvents(event: ChatExtAttrEvent, from: RelayEventPublisherData.From) {
        // Get the value of the a tag.
        guard let coordinates = event.replaceableEventCoordinates() else {
            return
        }
        let verifyId = coordinates.value

        guard let chatExtAttr = try? event.getExtAttr(using: self.keyPair) else {
            return
        }

        // Verify createdAt; because chatExtAttr must be saved, verification happens after decryption.
        guard self.delegate?.createdAtVerify(id: verifyId, createdAt: event.createdAt, data: chatExtAttr) == true else {
            return
        }

        guard let counterpartPubkey = event.identifier else {
            return
        }
        let isNotify = from != .historyTask
        let chatType = chatExtAttr.type.flatMap { ChatType(rawValue: $0) }
        switch chatType {
        case .some(.dm):
            forDm(id: counterpartPubkey, chatExtAttr: chatExtAttr, isNotify: isNotify)
        case .some(.group):
            forGroup(id: counterpartPubkey, chatExtAttr: chatExtAttr, isNotify: isNotify)
        case .some(.channel):
            forChannel(id: counterpartPubkey, chatExtAttr: chatExtAttr, isNotify: isNotify)
        case .some(.team), .none:
            break
        }
        do {
            try ChatOpr.shared.upsert(id: counterpartPubkey, attr: chatExtAttr, isNotify: isNotify)
        } catch {
            // Do not clean up the index if the chat attributes failed to save, to keep deletedMsgAt consistent with the local index state.
            return
        }
        if let deletedMsgAt = chatExtAttr.deletedMsgAt {
            // Also clean up the local message index up to and including deletedMsgAt.
            try? MessageFTSOpr.shared.delete(chatId: counterpartPubkey, deletedMsgAt: deletedMsgAt)
        }
    }

    private func forDm(id: String, chatExtAttr: ChatExtAttr, isNotify: Bool) {
        // Save if either one has a value.
        if chatExtAttr.alias != nil || chatExtAttr.remark != nil {
            try? userMetadataOpr.upsert(pubkey: id, alias: chatExtAttr.alias, remark: chatExtAttr.remark, isNotify: isNotify)
        }
    }

    private func forGroup(id: String, chatExtAttr: ChatExtAttr, isNotify: Bool) {
        if chatExtAttr.remark != nil || chatExtAttr.saveToContacts != nil || chatExtAttr.onScreenNames != nil {
            try? GroupMetadataOpr.shared.updateExtraInfo(
                id: id,
                remark: chatExtAttr.remark,
                saveToContacts: chatExtAttr.saveToContacts,
                onScreenNames: chatExtAttr.onScreenNames,
                isNotify: isNotify
            )
        }
    }

    private func forChannel(id: String, chatExtAttr: ChatExtAttr, isNotify: Bool) {
        if chatExtAttr.remark != nil || chatExtAttr.saveToContacts != nil || chatExtAttr.onScreenNames != nil {
            try? ChannelMetadataOpr.shared.updateExtraInfo(
                id: id,
                remark: chatExtAttr.remark,
                saveToContacts: chatExtAttr.saveToContacts,
                onScreenNames: chatExtAttr.onScreenNames,
                isNotify: isNotify
            )
        }
    }
}
