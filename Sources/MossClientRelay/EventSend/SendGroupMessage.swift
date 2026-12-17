//
//  SendGroupMessage.swift
//  MOSS
//

import MossClientDB
import Foundation
import MossKit
import MossNostrKit
import MossNostrKitRelay

public final class SendGroupMessage: EventCreate {

    private let keyPair: KeyPair

    private var maxExpiredTime: Int {
        return RelayEnvironment.maxBARMessageExpiredTime
    }

    public init(keyPair: KeyPair) {
        self.keyPair = keyPair
    }

    @discardableResult
    public func sendWithAsync(
        rumor: MessageEventOfGroup,
        randomKeypair: KeyPair? = nil
    ) async throws -> GiftWrapEvent {
        let event = try generateEvent(rumor: rumor, randomKeypair: randomKeypair)
        try await sendWithAsync(event: event)
        return event
    }

    @discardableResult
    public func sendWithAsync(event: GiftWrapEvent) async throws -> RelaySendEvent {
        return try await withCheckedThrowingContinuation { continuation in
            guard let commonRelayPool = RelayEnvironment.commonRelayPool() else {
                continuation.resume(throwing: CommonRelayPoolError.relayConnect)
                return
            }
            commonRelayPool.publishEvent(event) { result in
                switch result {
                case .success(let relaySendEvent):
                    CommonSubscriber.recordPublishedEvent(eventId: event.id)
                    RelayEventPublisher.shared.send(event, from: .sendEvent)
                    continuation.resume(returning: relaySendEvent)
                case .failure(let error):
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    /// Wraps a Rumor in a GiftWrapEvent.
    /// - Note: This method adds the burn-after-read tag to the giftwrap.
    public func generateEvent(
        rumor: MessageEventOfGroup,
        randomKeypair: KeyPair? = nil
    ) throws -> GiftWrapEvent {
        let genPubkey = rumor.genPubkey
        let groupId = rumor.getChatId(myPubkey: keyPair.publicKeyHex) ?? ""
        let barTags = getBARTags(groupId: groupId)
        let giftWrap = try CreateGiftWrap(
            withRumor: rumor,
            toRecipient: genPubkey,
            k: rumor.kind,
            tags: barTags,
            signedBy: keyPair,
            randomKeypair: randomKeypair
        )
        return giftWrap
    }

    /// Builds the GiftWrapEvent for a group chat message.
    /// - Note: This method adds the burn-after-read tag.
    public func generateEvent(
        groupId id: String,
        genPubkey: String,
        plaintext: String,
        messageType: MessageType,
        quote: (id: String, pubkey: String)? = nil,
        tagExtra: EventTagExtra? = nil,
        createdAt: Int64? = nil
    ) throws -> GiftWrapEvent {
        let rumor = try generateRumor(
            groupId: id,
            genPubkey: genPubkey,
            plaintext: plaintext,
            messageType: messageType,
            quote: quote,
            tagExtra: tagExtra,
            createdAt: createdAt
        )
        return try generateEvent(rumor: rumor)
    }

    /// Builds the GiftWrapEvent for a group notification message.
    /// - Note: This method does not add the burn-after-read tag.
    public func generateNotificationEvent(
        groupID: String,
        genPubkey: String,
        notification: NotificationMessage,
        createdAt: Int64? = nil
    ) throws -> GiftWrapEvent {
        let createdAt = createdAt ?? RelayEnvironment.currentTimestamp
        guard let plaintext = notification.toJsonString() else {
            throw EventSendError.jsonEncodingError
        }
        var tags: [Tag] = []
        // Add the message type tag.
        tags.append(Tag.messageType(MessageType.notification.rawValue))
        // Pass a random number so that multiple messages with identical content can be sent at the same time.
        let nonce = generateNonce()
        tags.append(Tag(name: .nonce, value: String(nonce)))
        // Add the version tag.
        if let resolveResult = MessageVersionResolver.shared.resolve(tags: tags, content: plaintext) {
            tags.append(Tag(name: .version, value: resolveResult.version))
            if let localization = resolveResult.localization {
                tags.append(Tag(name: .fallback, value: localization))
            }
        }
        // Regular message
        let rumor = try CreateGroupMessageRumor(
            groupId: groupID,
            content: plaintext,
            genPubkey: genPubkey,
            tags: tags,
            createdAt: createdAt,
            signedBy: keyPair
        )
        let giftWrap = try CreateGiftWrap(
            withRumor: rumor,
            toRecipient: genPubkey,
            k: rumor.kind,
            signedBy: keyPair
        )
        return giftWrap
    }

    /// Builds the Rumor for a group message.
    /// - Note: This method adds the burn-after-read tag.
    public func generateRumor(
        groupId id: String,
        genPubkey: String,
        plaintext: String,
        messageType: MessageType,
        quote: (id: String, pubkey: String)? = nil,
        tagExtra: EventTagExtra? = nil,
        createdAt: Int64? = nil
    ) throws -> MessageEventOfGroup {
        let createdAt = createdAt ?? RelayEnvironment.currentTimestamp
        var tags: [Tag] = []
        // Add the reply tag.
        if let quote {
            if quote.pubkey.isEmpty {
                tags.append(Tag.event(quote.id, otherParameters: ["", TagMarker.quote.rawValue]))
            } else {
                tags.append(Tag.event(quote.id, otherParameters: ["", TagMarker.quote.rawValue, quote.pubkey]))
            }
        }
        // Add the message type tag.
        tags.append(Tag.messageType(messageType.rawValue))

        // Add the extra tag.
        if let tagExtra, let tagExtraString = tagExtra.toJsonString() {
            tags.append(Tag.extra(tagExtraString))
        }
        // Pass a random number so that multiple messages with identical content can be sent at the same time.
        let nonce = generateNonce()
        tags.append(Tag(name: .nonce, value: String(nonce)))

        // Add the burn-after-read tag (build the complete set of non-version tags first).
        let barTags = getBARTags(groupId: id)
        if barTags.count > 0 {
            tags += barTags
        }

        // Add the version tag (after all other tags are ready).
        if let resolveResult = MessageVersionResolver.shared.resolve(tags: tags, content: plaintext) {
            tags.append(Tag(name: .version, value: resolveResult.version))
            if let localization = resolveResult.localization {
                tags.append(Tag(name: .fallback, value: localization))
            }
        }

        if barTags.count > 0 {
            // Burn-after-read message
            let rumor = try CreateGroupBARMessageRumor(
                groupId: id,
                content: plaintext,
                genPubkey: genPubkey,
                tags: tags,
                createdAt: createdAt,
                signedBy: keyPair
            )
            return rumor
        } else {
            // Regular message
            let rumor = try CreateGroupMessageRumor(
                groupId: id,
                content: plaintext,
                genPubkey: genPubkey,
                tags: tags,
                createdAt: createdAt,
                signedBy: keyPair
            )
            return rumor
        }
    }

    /// Generates a random 10-digit number.
    private func generateNonce() -> Int {
        let randomDouble = Double.random(in: 1...9)
        let result = Int(randomDouble * 1_000_000_000)
        return result
    }

    /// Adds the burn-after-read tag.
    private func getBARTags(groupId id: String) -> [Tag] {
        let chatEntity = ChatOpr.shared.find(id: id)
        let ttl = chatEntity?.metadata?.barTTL ?? 0
        var tags: [Tag] = []
        if ttl > 0 {
            let currentTimes = Date().currentTimestamp
            // Current time + 30 days + ttl.
            let expiration = currentTimes + maxExpiredTime + ttl

            tags.append(Tag(name: .label, value: RelayEventConstants.burnAfterReadLabel))
            tags.append(Tag(name: .expiration, value: String(expiration)))
            tags.append(Tag(name: .ttl, value: String(ttl)))
        }
        return tags
    }
}
