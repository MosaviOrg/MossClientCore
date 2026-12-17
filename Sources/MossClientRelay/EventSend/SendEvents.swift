//
//  SendEvents.swift
//  MOSS
//

import Foundation
import MossNostrKit
import MossNostrKitRelay

/// Sends events in batches.
public final class SendEvents {
    private let keyPair: KeyPair

    public init(keyPair: KeyPair) {
        self.keyPair = keyPair
    }

    @discardableResult
    public func sendEventsAsync(events: [NostrEvent]) async throws -> RelaySendEvent {
        return try await withCheckedThrowingContinuation { continuation in
            guard let commonRelayPool = RelayEnvironment.commonRelayPool() else {
                continuation.resume(throwing: CommonRelayPoolError.relayConnect)
                return
            }
            commonRelayPool.publishEvents(events) { result in
                switch result {
                case .success(let relaySendEvent):
                    events.forEach({
                        CommonSubscriber.recordPublishedEvent(eventId: $0.id)
                    })
                    events.forEach({ RelayEventPublisher.shared.send($0, from: .sendEvent) })

                    continuation.resume(returning: relaySendEvent)
                case .failure(let error):
                    continuation.resume(throwing: error)
                }
            }
        }
    }
}
