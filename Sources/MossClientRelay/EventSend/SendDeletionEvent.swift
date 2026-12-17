//
//  SendDeletionEvent.swift
//  MOSS
//

import Foundation
import MossClientCore
import MossNostrKit
import MossNostrKitRelay

/// Sends a kind-5 deletion event,
/// mainly to recall chat messages.
public final class SendDeletionEvent: EventCreate {
    private let keyPair: KeyPair

    public init(keyPair: KeyPair) {
        self.keyPair = keyPair
    }

    /// - Parameters:
    ///   - to pubkey: The user's chat counterpart, so they can receive the deletion event.
    public func sendEvent(
        ids: [String],
        reason: String? = nil,
        to pubkey: String,
        completion: @escaping CommonRelayPool.EventSenderCompletion
    ) {
        do {
            let ptag = Tag.pubkey(pubkey)
            let event = try CreateDeletion(
                ids: ids,
                reason: reason,
                extrTags: [ptag],
                signedBy: keyPair
            )
            guard let commonRelayPool = RelayEnvironment.commonRelayPool() else {
                completion(.failure(.relayConnect))
                return
            }
            commonRelayPool.publishEvent(event) { result in
                switch result {
                case .success(let relaySendEvent):
                    CommonSubscriber.recordPublishedEvent(eventId: event.id)
                    ChannelAggregateSubscriber.recordPublishedEvent(eventId: event.id)
                    RelayEventPublisher.shared.send(event, from: .sendEvent)
                    completion(.success(relaySendEvent))
                case .failure(let error):
                    completion(.failure(error))
                }
            }
        } catch {
            MSLogger.error("SendDeletionEvent send Event Error: \(error)", category: .relay)
            completion(.failure(.eventSend))
        }
    }

    /// - Parameters:
    ///   - to pubkey: The user's chat counterpart, so they can receive the deletion event.
    @discardableResult
    public func sendEventAsync(
        ids: [String],
        reason: String? = nil,
        to pubkey: String
    ) async throws -> RelaySendEvent {
        return try await withCheckedThrowingContinuation { continuation in
            sendEvent(ids: ids, reason: reason, to: pubkey) { result in
                switch result {
                case .success(let relaySendEvent):
                    continuation.resume(returning: relaySendEvent)
                case .failure(let error):
                    continuation.resume(throwing: error)
                }
            }
        }
    }
}
