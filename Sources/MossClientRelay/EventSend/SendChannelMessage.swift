//
//  SendChannelMessage.swift
//  MOSS
//

import MossClientDB
import Foundation
import MossNostrKit
import MossNostrKitRelay

/// Sends a channel message.
public final class SendChannelMessage: EventCreate {
    private let keyPair: KeyPair

    public init(keyPair: KeyPair) {
        self.keyPair = keyPair
    }

    public func generateEvent(
        channelId: String,
        content: String,
        messageType: MessageType,
        quote: (id: String, pubkey: String)? = nil,
        tagExtra: EventTagExtra? = nil,
        createdAt: Int64? = nil
    ) throws -> MessageEventOfChannel {
        let createdAt = createdAt ?? RelayEnvironment.currentTimestamp
        var tags: [Tag] = []
        if let quote {
            if quote.pubkey.isEmpty {
                tags.append(Tag.event(quote.id, otherParameters: ["", TagMarker.quote.rawValue]))
            } else {
                tags.append(Tag.event(quote.id, otherParameters: ["", TagMarker.quote.rawValue, quote.pubkey]))
            }
        }

        tags.append(Tag.messageType(messageType.rawValue))

        if let tagExtra, let tagExtraString = tagExtra.toJsonString() {
            tags.append(Tag.extra(tagExtraString))
        }

        // Avoid producing the same event id when identical content is sent within the same second.
        tags.append(Tag(name: .nonce, value: String(generateNonce())))

        // Add the version tag.
        if let resolveResult = MessageVersionResolver.shared.resolve(tags: tags, content: content) {
            tags.append(Tag(name: .version, value: resolveResult.version))
            if let localization = resolveResult.localization {
                tags.append(Tag(name: .fallback, value: localization))
            }
        }

        return try CreateChannelMessage(
            channelId: channelId,
            content: content,
            tags: tags,
            createdAt: createdAt,
            signedBy: keyPair
        )
    }

    @discardableResult
    public func sendWithAsync(event: MessageEventOfChannel) async throws -> RelaySendEvent {
        guard let commonRelayPool = RelayEnvironment.commonRelayPool() else {
            throw CommonRelayPoolError.relayConnect
        }
        let result = try await commonRelayPool.publishEventAsync(event)
        ChannelAggregateSubscriber.recordPublishedEvent(eventId: event.id)
        RelayEventPublisher.shared.send(event, from: .sendEvent)
        return result
    }

    private func generateNonce() -> Int {
        let randomDouble = Double.random(in: 1...9)
        return Int(randomDouble * 1_000_000_000)
    }
}
