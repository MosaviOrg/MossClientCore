//
//  SendBurnAfterReadTTL.swift
//  MOSS
//

import MossClientDB
import MossNostrKit
import MossNostrKitRelay

/// Sends the burn-after-read TTL setting event.
public final class SendBurnAfterReadTTL: EventCreate {
    private let keyPair: KeyPair

    public init(keyPair: KeyPair) {
        self.keyPair = keyPair
    }

    @discardableResult
    public func sendEventAsync(
        content: BurnAfterReadTTLContent,
        id: String,
        type: ChatType
    ) async throws -> RelaySendEvent {
        let event = try generateEvent(
            content: content,
            id: id,
            type: type
        )
        guard let commonRelayPool = RelayEnvironment.commonRelayPool() else {
            throw CommonRelayPoolError.relayConnect
        }
        let result = try await commonRelayPool.publishEventAsync(event)
        CommonSubscriber.recordPublishedEvent(eventId: event.id)
        RelayEventPublisher.shared.send(event, from: .sendEvent)
        return result
    }

    public func generateEvent(
        content: BurnAfterReadTTLContent,
        id: String,
        type: ChatType
    ) throws -> BurnAfterReadTTLEvent {
        switch type {
        case .dm:
            return try generateEvent(content: content, recipient: id)
        default:
            throw EventSendError.invalidChatType
        }
    }

    /// Builds the burn-after-read TTL setting event for a direct chat.
    public func generateEvent(
        content: BurnAfterReadTTLContent,
        recipient pubkey: String
    ) throws -> BurnAfterReadTTLEvent {
        guard let plaintext = content.toJsonString() else {
            throw EventSendError.jsonEncodingError
        }

        let identifier = NostrUtils.sortedJoinedHash([pubkey, keyPair.publicKeyHex])
        let tags = [
            Tag(name: .label, value: RelayEventConstants.burnAfterReadLabel, otherParameters: [ChatType.dm.desc]),
            Tag(name: .pubkey, value: pubkey)
        ]

        // Create the event.
        return try CreateBurnAfterReadTTLEvent(
            withContent: plaintext,
            toRecipient: pubkey,
            identifier: identifier,
            tags: tags,
            signedBy: keyPair
        )
    }
}
