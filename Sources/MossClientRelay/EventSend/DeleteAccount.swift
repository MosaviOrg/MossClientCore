//
//  DeleteAccount.swift
//  MOSS
//

import Combine
import MossClientCore
import Foundation
import MossNostrKit
import MossNostrKitRelay

/// Deletes the user's account by sending an event with specific content to mark the account as deleted.
public final class DeleteAccount: EventCreate {

    private let keyPair: KeyPair

    // MARK: Initialization
    public init(keyPair: KeyPair) {
        self.keyPair = keyPair
    }

    public static func generateEvent(keyPair: KeyPair) throws -> NostrEvent {
        let deleteAccount = DeleteAccount(keyPair: keyPair)
        let event = try deleteAccount.generateEvent(keyPair: keyPair)
        return event
    }

    // MARK: Private Methods
    private func generateMetadata() -> UserMetadata {
        let metadata = UserMetadata(
            name: "nobody",
            about: "account deleted",
            pictureURL: nil,
            website: nil,
            bannerPictureURL: nil,
            nostrAddress: nil,
            displayName: nil,
            deleted: true
        )
        return metadata
    }

    private func generateEvent(keyPair: KeyPair) throws -> NostrEvent {
        let metadata = generateMetadata()
        let event = try CreateMetadataEvent(withUserMetadata: metadata, signedBy: keyPair)
        return event
    }

    // MARK: Public Methods
    /// Sends the event and returns the result through completion.
    /// - Parameter completion: The callback for the event send result.
    public func sendEvent(with completion: @escaping CommonRelayPool.EventSenderCompletion) {
        do {
            let event = try generateEvent(keyPair: keyPair)
            guard let commonRelayPool = RelayEnvironment.commonRelayPool() else {
                completion(.failure(.relayConnect))
                return
            }
            commonRelayPool.publishEvent(event, with: completion)
        } catch {
            MSLogger.error("DeleteAccount send Event Error: \(error)", category: .relay)
            completion(.failure(.relayConnect))
        }
    }
}
