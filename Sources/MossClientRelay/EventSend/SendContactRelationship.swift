//
//  SendContactRelationship.swift
//  MOSS
//

import MossClientDB
import MossClientCore
import Foundation
import MossKit
import MossNostrKit
import MossNostrKitRelay

// Sends contact relationship events.
public final class SendContactRelationship: EventCreate {
    private let keyPair: KeyPair

    public init(keyPair: KeyPair) {
        self.keyPair = keyPair
    }

    // MARK: - apply: Send Friend Request
    public func sendEvent(
        recipient: String,
        state: ContactRelationshipContent.State,
        text: String?,
        timestamp: Int64? = nil,
        completion: @escaping CommonRelayPool.EventSenderCompletion
    ) {
        do {
            // Query events the user has already sent and extract some of their data.
            let data = ContactRelationshipOpr.shared.findRelationShip(to: recipient)

            let currentTime = timestamp ?? Int64(Date().currentTimestamp)
            let content = ContactRelationshipContent(
                state: state,
                text: text,
                stateTime: currentTime,
                // Actively sending a friend request should clear the deleted flag.
                deleted: false,
                deletedTime: currentTime - 1,
                blocked: data?.blocked,
                blockedTime: data?.blockedTime
            )

            let event = try CreateContactRelationship(
                recipient: recipient,
                content: content,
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
                    RelayEventPublisher.shared.send(event, from: .sendEvent)
                    completion(.success(relaySendEvent))
                case .failure(let error):
                    completion(.failure(error))
                }
            }
        } catch {
            MSLogger.error("SendContactRelationship send Event Error: \(error)", category: .relay)
            completion(.failure(.eventSend))
        }
    }

    public func sendEventAsync(
        recipient: String,
        state: ContactRelationshipContent.State,
        text: String?,
        timestamp: Int64? = nil
    ) async throws -> RelaySendEvent {
        return try await withCheckedThrowingContinuation { continuation in
            sendEvent(
                recipient: recipient,
                state: state,
                text: text,
                timestamp: timestamp
            ) { result in
                switch result {
                case .success(let relaySendEvent):
                    continuation.resume(returning: relaySendEvent)
                case .failure(let error):
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    // MARK: - delete: Delete Friend
    public func sendEvent(
        recipient: String,
        deleted: Bool,
        timestamp: Int64? = nil,
        completion: @escaping CommonRelayPool.EventSenderCompletion
    ) {
        do {
            // Query events the user has already sent and extract some of their data.
            let data = ContactRelationshipOpr.shared.findRelationShip(to: recipient)

            let currentTime = timestamp ?? Int64(Date().currentTimestamp)
            let content = ContactRelationshipContent(
                // Keep all other data unchanged except deleted.
                state: data?.state,
                text: data?.text,
                stateTime: data?.stateTime,

                deleted: deleted,
                deletedTime: currentTime,

                blocked: data?.blocked,
                blockedTime: data?.blockedTime
            )

            let event = try CreateContactRelationship(
                recipient: recipient,
                content: content,
                signedBy: keyPair
            )
            guard let commonRelayPool = RelayEnvironment.commonRelayPool() else {
                completion(.failure(.relayConnect))
                return
            }
            commonRelayPool.publishEvent(event) { result in
                switch result {
                case .success(let relaySendEvent):
                    RelayEventPublisher.shared.send(event, from: .sendEvent)
                    completion(.success(relaySendEvent))
                case .failure(let error):
                    completion(.failure(error))
                }
            }
        } catch {
            MSLogger.error("SendContactRelationship send Event Error: \(error)", category: .relay)
            completion(.failure(.eventSend))
        }
    }

    public func sendEventAsync(
        recipient: String,
        deleted: Bool,
        timestamp: Int64? = nil
    ) async throws -> RelaySendEvent {
        return try await withCheckedThrowingContinuation { continuation in
            sendEvent(
                recipient: recipient,
                deleted: deleted,
                timestamp: timestamp
            ) { result in
                switch result {
                case .success(let relaySendEvent):
                    continuation.resume(returning: relaySendEvent)
                case .failure(let error):
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    // MARK: - block: Block Friend
    public func sendEvent(
        recipient: String,
        blocked: Bool,
        timestamp: Int64? = nil,
        completion: @escaping CommonRelayPool.EventSenderCompletion
    ) {
        do {
            // Query events the user has already sent and extract some of their data.
            let data = ContactRelationshipOpr.shared.findRelationShip(to: recipient)

            let currentTime = timestamp ?? Int64(Date().currentTimestamp)
            let content = ContactRelationshipContent(
                // Keep all other data unchanged except blocked.
                state: data?.state,
                text: data?.text,
                stateTime: data?.stateTime,
                deleted: data?.deleted,
                deletedTime: data?.deletedTime,

                blocked: blocked,
                blockedTime: currentTime
            )

            let event = try CreateContactRelationship(
                recipient: recipient,
                content: content,
                signedBy: keyPair
            )
            guard let commonRelayPool = RelayEnvironment.commonRelayPool() else {
                completion(.failure(.relayConnect))
                return
            }
            commonRelayPool.publishEvent(event) { result in
                switch result {
                case .success(let relaySendEvent):
                    RelayEventPublisher.shared.send(event, from: .sendEvent)
                    completion(.success(relaySendEvent))
                case .failure(let error):
                    completion(.failure(error))
                }
            }
        } catch {
            MSLogger.error("SendContactRelationship send Event Error: \(error)", category: .relay)
            completion(.failure(.eventSend))
        }
    }

    public func sendEventAsync(
        recipient: String,
        blocked: Bool,
        timestamp: Int64? = nil
    ) async throws -> RelaySendEvent {
        return try await withCheckedThrowingContinuation { continuation in
            sendEvent(
                recipient: recipient,
                blocked: blocked,
                timestamp: timestamp
            ) { result in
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
