//
//  RelayEnvironment+FetchQueue.swift
//  MossClientRelay
//

import MossNostrKit

private enum RelayFetchQueueStorage {
    static var eventsTagFetchQueue = EventsTagFetchQueue()
    static var metadataFetchQueue = MetadataFetchQueue()
}

/// Convenience accessor for the current account's event tag fetch queue.
public var eventsTagFetchQueue: EventsTagFetchQueue {
    RelayEnvironment.eventsTagFetchQueue
}

/// Convenience accessor for the current account's user metadata fetch queue.
public var metadataFetchQueue: MetadataFetchQueue {
    RelayEnvironment.metadataFetchQueue
}

public extension RelayEnvironment {
    // MARK: - Event Fetch Queues

    /// The current account's event tag fetch queue.
    static var eventsTagFetchQueue: EventsTagFetchQueue {
        RelayFetchQueueStorage.eventsTagFetchQueue
    }

    /// The current account's user metadata fetch queue.
    static var metadataFetchQueue: MetadataFetchQueue {
        RelayFetchQueueStorage.metadataFetchQueue
    }

    /// Recreates the event fetch queues for the current account.
    static func configureFetchQueues(keyPair: KeyPair) {
        clearFetchQueues()
        RelayFetchQueueStorage.eventsTagFetchQueue = EventsTagFetchQueue(keyPair: keyPair)
        RelayFetchQueueStorage.metadataFetchQueue = MetadataFetchQueue(keyPair: keyPair)
    }

    /// Cancels all pending event fetch requests for the current account.
    static func clearFetchQueues() {
        RelayFetchQueueStorage.eventsTagFetchQueue.cancel()
        RelayFetchQueueStorage.metadataFetchQueue.cancel()
    }
}
