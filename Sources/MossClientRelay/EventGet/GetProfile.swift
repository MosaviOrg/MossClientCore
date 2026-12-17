//
//  GetProfile.swift
//  MOSS
//

import MossClientDB
import Combine
import Foundation
import MossNostrKit

/// Fetches UserMetadata.
public final class GetProfile: EventsFetcher {
    public typealias ProfileCompletion = ((Result<UserMetadata, EventsFetcherError>) -> Void)
    public typealias MetadataModelCompletion = ((Result<UserMetadataEntity?, EventsFetcherError>) -> Void)

    /// Fetches the user metadata for a pubkey.
    /// - Does not insert into the database.
    public func get(pubkey: String, completion: @escaping ProfileCompletion) {
        let filter = Filter(authors: [pubkey], kinds: [EventKind.metadata.rawValue], limit: 1)

        super.fetch(filters: [filter]) { result in
            switch result {
            case .success(let events):
                // The relay keeps only one event, so taking the latest one is enough.
                if let event = events.first as? MetadataEvent, let metadata = event.userMetadata {
                    completion(.success(metadata))
                } else {
                    completion(.failure(.emptyEvent))
                }
            case .failure(let error):
                completion(.failure(error))
            }
        }
    }

    public func getAsync(pubkey: String) async throws -> UserMetadata? {
        return try await withCheckedThrowingContinuation { continuation in
            self.get(
                pubkey: pubkey
            ) { result in
                switch result {
                case .success(let metadata):
                    continuation.resume(returning: metadata)
                case .failure(let error):
                    switch error {
                    case .emptyEvent:
                        continuation.resume(returning: nil)
                    default:
                        continuation.resume(throwing: error)
                    }
                }
            }
        }
    }

    /// Fetches user info in batches.
    public func getAsync(pubkeys: [String]) async throws -> [String: UserMetadata] {
        let filter = Filter(authors: pubkeys, kinds: [EventKind.metadata.rawValue])
        let events = try await fetchAsync(filters: [filter])
        return metadataMap(from: events)
    }

    private func metadataMap(from events: [NostrEvent]) -> [String: UserMetadata] {
        var metadataMap: [String: UserMetadata] = [:]
        for event in events {
            if let event = event as? MetadataEvent, let userMetadata = event.userMetadata {
                if let m = metadataMap[event.pubkey], (m.createdAt ?? 0) > (userMetadata.createdAt ?? 0) {
                    continue
                }
                metadataMap[event.pubkey] = userMetadata
            }
        }
        return metadataMap
    }

    /// Searches for user info, returning the alias and remark from the database if present, and updates the database.
    /// - If the data returned by the relay is older, returns the data from the database.
    /// - If nothing is found but the database has data, returns the data from the database.
    public func search(pubkey: String, completion: @escaping MetadataModelCompletion) {
        self.get(
            pubkey: pubkey
        ) { result in
            switch result {
            case .success(let metadata):
                let newEntity = UserMetadataOpr.shared.updateMetadataIntoDb(pubkey: pubkey, metadata: metadata)
                completion(.success(newEntity))
            case .failure(let error):
                switch error {
                case .emptyEvent:
                    // If there is no data, return the data from the database.
                    let newEntity = UserMetadataOpr.shared.updateMetadataIntoDb(pubkey: pubkey, metadata: nil)
                    completion(.success(newEntity))
                default:
                    completion(.failure(error))
                }
            }
        }
    }

    public func searchAsync(pubkey: String) async throws -> UserMetadataEntity? {
        return try await withCheckedThrowingContinuation { continuation in
            self.search(
                pubkey: pubkey
            ) { result in
                switch result {
                case .success(let metadata):
                    continuation.resume(returning: metadata)
                case .failure(let error):
                    continuation.resume(throwing: error)
                }
            }
        }
    }
}
