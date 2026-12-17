//
//  EventsTagFetchQueue.swift
//  MossClientRelay
//

import Foundation
import MossNostrKit

/// Relay query queue that fetches events by e tag.
/// Fetched events are published through `RelayEventPublisher`.
/// On failure, fetch records whose failure count exceeds the threshold are cleaned up.
public final class EventsTagFetchQueue {

    private var fetchQueue: EventFetchQueue?

    public init(keyPair: KeyPair? = nil) {
        self.fetchQueue = EventFetchQueue(
            getFetchIdBlock: { event in
                return event.firstValueForTagName(.event) ?? event.id
            },
            filtersCreator: { ids in
                return [Filter(events: ids)]
            },
            listener: self.listener,
            failedListener: self.failedListener,
            keyPair: keyPair
        )
    }

    deinit {
        fetchQueue = nil
    }

    /// Adds an event request to the queue.
    /// - Parameter eventId: The event ID.
    public func add(eventId: String) {
        fetchQueue?.add(id: eventId)
    }

    /// Cleans up fetch records whose failure count exceeds the threshold.
    public func clear() {
        fetchQueue?.removeFailedFetchId()
    }

    /// Cancels all pending requests.
    public func cancel() {
        fetchQueue?.cancel()
        fetchQueue = nil
    }

    private func listener(event: NostrEvent) {
        RelayEventPublisher.shared.send(event, from: .fetchQueue)
    }

    /// Updates lastFetchAt when fetching data fails.
    private func failedListener(id: String) {
        clear()
    }
}
