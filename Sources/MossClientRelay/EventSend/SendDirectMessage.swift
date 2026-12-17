//
//  SendDirectMessage.swift
//  MOSS
//

import MossClientDB
import MossClientCore
import Foundation
import MossNostrKit
import MossNostrKitRelay

public final class SendDirectMessage: EventCreate {
    private let keyPair: KeyPair

    private var maxExpiredTime: Int {
        return RelayEnvironment.maxBARMessageExpiredTime
    }

    public init(keyPair: KeyPair) {
        self.keyPair = keyPair
    }

    @discardableResult
    public func sendEventAsync(
        recipient: String,
        plaintext: String,
        messageType: MessageType,
        quote: (id: String, pubkey: String)? = nil,
        tagExtra: EventTagExtra? = nil,
        greetings: Bool = false,
        createdAt: Int64? = nil
    ) async throws -> RelaySendEvent {
        return try await withCheckedThrowingContinuation { continuation in
            let event = try? generateEvent(
                recipient: recipient,
                plaintext: plaintext,
                messageType: messageType,
                quote: quote,
                tagExtra: tagExtra,
                greetings: greetings,
                createdAt: createdAt
            )
            guard let event else {
                MSLogger.error("SendDirectMessage send Event Error", category: .relay)
                continuation.resume(throwing: CommonRelayPoolError.eventSend)
                return
            }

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

    public func generateEvent(
        recipient: String,
        plaintext: String,
        messageType: MessageType,
        quote: (id: String, pubkey: String)? = nil,
        tagExtra: EventTagExtra? = nil,
        greetings: Bool = false,
        createdAt: Int64? = nil
    ) throws -> MessageEventOfDM {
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

        // Add the burn-after-read tag.
        let chatEntity = ChatOpr.shared.find(id: recipient)
        let ttl = chatEntity?.metadata?.barTTL ?? 0

        if ttl > 0 {
            let currentTimes = Date().currentTimestamp
            // Current time + 30 days + ttl.
            let expiration = currentTimes + maxExpiredTime + ttl

            tags.append(Tag(name: .label, value: RelayEventConstants.burnAfterReadLabel))
            tags.append(Tag(name: .expiration, value: String(expiration)))
            tags.append(Tag(name: .ttl, value: String(ttl)))
        }

        // Add the extra tag.
        if let tagExtra {
            let tagExtra = try tagExtra.encrypted(using: keyPair, recipientPubkey: recipient)
            if let tagExtraString = tagExtra.toJsonString() {
                tags.append(Tag.extra(tagExtraString))
            }
        }

        // Add the greeting tag.
        if greetings {
            tags.append(Tag.greetings())
        }

        // Add the version tag.
        if let resolveResult = MessageVersionResolver.shared.resolve(tags: tags, content: plaintext) {
            tags.append(Tag(name: .version, value: resolveResult.version))
            if let localization = resolveResult.localization {
                tags.append(Tag(name: .fallback, value: localization))
            }
        }

        if ttl > 0 {
            let event = try CreateBurnAfterReadMsg(
                withContent: plaintext,
                toRecipient: recipient,
                tags: tags,
                createdAt: createdAt,
                signedBy: keyPair
            )
            return event
        } else {
            let event = try CreateDirectMessage(
                withContent: plaintext,
                toRecipient: recipient,
                tags: tags,
                createdAt: createdAt,
                signedBy: keyPair
            )
            return event
        }
    }

    @discardableResult
    public func sendWithAsync(event: MessageEventOfDM) async throws -> RelaySendEvent {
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
}
