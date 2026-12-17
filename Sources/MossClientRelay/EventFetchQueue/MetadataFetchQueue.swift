//
//  MetadataFetchQueue.swift
//  MossClientRelay
//

import MossClientDB
import Foundation
import MossKit
import MossNostrKit

/// ``UserMetadata`` relay query queue.
/// - Fetches user data through the queue.
/// - Metadata returned by the relay is inserted directly into the database.
/// - Callers can observe DB UserEntiy notifications.
public final class MetadataFetchQueue {

    private var fetchQueue: EventFetchQueue?

    /// Stores the public keys of all users that have been fetched.
    private var fetchedPubekySet: Set<String> = []

    /// The cache duration for fetched data, in days; data older than this is fetched again.
    private let CACHE_TIME: Int = 1 * 24 * 60 * 60

    private let queue: DispatchQueue = DispatchQueue(label: "com.metadata.fetch.queue", qos: .utility)

    private func listener(event: NostrEvent) {
        if let event = event as? MetadataEvent, let metadata = event.userMetadata {
            UserMetadataOpr.shared.updateMetadataIntoDb(pubkey: event.pubkey, metadata: metadata)
        }
    }

    public init(keyPair: KeyPair? = nil) {
        self.fetchQueue = EventFetchQueue(
            getFetchIdBlock: { event in
                return event.pubkey
            },
            filtersCreator: { ids in
                return [Filter(authors: ids, kinds: [EventKind.metadata.rawValue])]
            },
            listener: self.listener,
            keyPair: keyPair
        )
    }

    deinit {
        fetchQueue = nil
    }

    /// Adds a metadata request to the queue.
    /// - Parameter pubkey: The user's public key.
    public func add(pubkey: String, lastFetchAt: Int? = nil) {
        guard pubkey.isValidPubkeyHex, let fetchQueue else {
            return
        }
        queue.async { [weak self] in
            guard let self else { return }
            if fetchedPubekySet.contains(pubkey) {
                // Fetch only when the interval exceeds the cache validity period.
                let lastFetchAt = lastFetchAt ?? 0
                let timeInterval = Date().currentTimestamp - lastFetchAt
                if timeInterval > CACHE_TIME {
                    fetchQueue.add(id: pubkey)
                }
            } else {
                fetchedPubekySet.insert(pubkey)
                // Always fetch on the app's first launch.
                fetchQueue.add(id: pubkey)
            }
        }
    }

    /// Cleans up fetch records whose failure count exceeds the threshold.
    public func clear() {
        queue.async { [weak self] in
            guard let self else { return }
            fetchQueue?.removeFailedFetchId()
            fetchedPubekySet.removeAll()
        }
    }

    /// Cancels all pending requests.
    public func cancel() {
        queue.sync {
            fetchQueue?.cancel()
            fetchQueue = nil
            fetchedPubekySet.removeAll()
        }
    }
}
