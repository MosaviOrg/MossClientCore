//
//  sendMetadata.swift
//  MOSS
//

import Foundation
import MossClientCore
import MossNostrKit
import MossNostrKitRelay

/// API for sending the user metadata event.
public final class SendMetadata: EventCreate {
    private let keyPair: KeyPair

    public init(keyPair: KeyPair) {
        self.keyPair = keyPair
    }

    public static func generateEvent(metadata: UserMetadata, keyPair: KeyPair) throws -> NostrEvent {
        let sendMetadata = SendMetadata(keyPair: keyPair)
        return try sendMetadata.CreateMetadataEvent(withUserMetadata: metadata, signedBy: keyPair)
    }

    public func sendEvent(metadata: UserMetadata, with completion: @escaping CommonRelayPool.EventSenderCompletion) {
        do {
            let event = try Self.generateEvent(metadata: metadata, keyPair: keyPair)
            guard let commonRelayPool = RelayEnvironment.commonRelayPool() else {
                completion(.failure(.relayConnect))
                return
            }
            commonRelayPool.publishEvent(event, with: completion)
        } catch {
            MSLogger.error("SendMetadata send Event Error: \(error)", category: .relay)
            completion(.failure(.relayConnect))
        }
    }
}
