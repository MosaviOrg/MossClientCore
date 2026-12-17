//
//  EventFetchQueue.swift
//  MossClientRelay
//

import Combine
import MossClientCore
import Foundation
import MossClientNet
import MossKit
import MossNostrKit
import MossNostrKitRelay

/// The transport used by the event fetch queue to load events.
public enum RelayEventFetchMode {
    case relay
    case api
}

/// The base event fetch queue.
final class EventFetchQueue {
    typealias FetchId = String
    private enum State: String {
        case waiting
        case fetching
        case failed
    }

    private let queue = DispatchQueue(label: "com.eventfetch.queue", qos: .utility)
    private let MAX_IDS_PER_FETCH = 400

    /// Limits requests to once every 0.5 seconds, collecting queued requests within 0.5s and sending them in one batch.
    private let throttler = Throttler(interval: 0.5)

    private var eventSubscriber: EventSubWithTimeout?

    private let keyPair: KeyPair?
    /// The request queue, [id: (state, request count)].
    private var fetchQueue: [FetchId: (state: State, times: Int)] = [:]

    /// Callback used to get the event fetch id.
    private let getFetchIdBlock: (NostrEvent) -> FetchId
    /// Callback through which the caller builds the Filter.
    private let filtersCreator: ([FetchId]) -> [Filter]
    /// Event listener through which the caller receives events.
    private let listener: (NostrEvent) -> Void
    /// Event listener called when fetching fails or the id has no data.
    private var failedListener: ((FetchId) -> Void)?

    var fetchMode: RelayEventFetchMode {
        if keyPair == nil {
            // If keyPair does not exist, ignore the configuration and use relay mode.
            return .relay
        }

        return RelayEnvironment.eventFetchMode
    }

    // MARK: - Initialization
    init(
        getFetchIdBlock: @escaping (NostrEvent) -> FetchId,
        filtersCreator: @escaping ([FetchId]) -> [Filter],
        listener: @escaping (NostrEvent) -> Void,
        failedListener: ((FetchId) -> Void)? = nil,
        keyPair: KeyPair?
    ) {
        if let commonRelayPool = RelayEnvironment.commonRelayPool() {
            self.eventSubscriber = EventSubWithTimeout(relayPool: commonRelayPool)
        }
        self.getFetchIdBlock = getFetchIdBlock
        self.filtersCreator = filtersCreator
        // Event listener; this function posts the notifications.
        self.listener = listener
        self.failedListener = failedListener
        self.keyPair = keyPair
    }

    /// Adds a fetch request.
    /// - Parameter id: A String that uniquely identifies each fetch request.
    func add(id: FetchId) {
        queue.async { [weak self] in
            guard let self else { return }
            guard self.eventSubscriber != nil else { return }
            if self.fetchQueue[id] == nil {
                self.fetchQueue[id] = (.waiting, 0)
                self.fetchThrottle()
            }
        }
    }

    /// Cancels all pending requests.
    /// Otherwise, after switching accounts, the listener callback accessing the database would crash.
    func cancel() {
        queue.sync {
            throttler.cancel()
            fetchQueue.removeAll()
            eventSubscriber?.cancel()
            eventSubscriber = nil
        }
    }

    /// Cleans up failed elements in the fetch queue.
    func removeFailedFetchId() {
        queue.async { [weak self] in
            guard let self else { return }

            self.fetchQueue = self.fetchQueue.filter { $0.value.state != .failed }
        }
    }

    // MARK: Private Methods

    /// Removes a fetch request.
    /// - Parameter id: A String that uniquely identifies each fetch request.
    private func remove(id: FetchId) {
        queue.async { [weak self] in
            guard let self else { return }
            _ = self.fetchQueue.removeValue(forKey: id)
        }
    }

    private func fetchThrottle() {
        throttler.throttle { [weak self] in
            guard let self else { return }
            self.queue.async {
                var fetchList: [FetchId] = []
                // Iterate over the queue, add fetchIDs in the waiting state to fetchList, change their state to fetching, and increment the request count.
                for (fetchID, (state, times)) in self.fetchQueue where (state == .waiting && fetchList.count <= self.MAX_IDS_PER_FETCH) {
                    fetchList.append(fetchID)
                    self.fetchQueue[fetchID] = (.fetching, times + 1)
                }
                self.fetchEvent(ids: fetchList)
            }

        }
    }

    private func fetchEvent(ids: [String]) {
        // If there are no ids to request, return immediately.
        if ids.isEmpty {
            return
        }
        switch fetchMode {
        case .api:
            fetchUsingApi(ids: ids)
        case .relay:
            fetchUsingRelay(ids: ids)
        }
    }

    private func fetchUsingRelay(ids: [String]) {
        guard let eventSubscriber else { return }
        let fitlers = filtersCreator(ids)
        var cancellable: AnyCancellable?
        let publisher = eventSubscriber.sub(filters: fitlers) { [weak self] in
            guard let self else { return }
            // This request is finished.
            cancellable?.cancel()
            cancellable = nil
            self.endFetch(ids: ids)
        }
        cancellable = publisher?.sink { [weak self] event in
            guard let self else { return }
            // Receive events.
            self.handleEvent(event)
        }
    }

    private func fetchUsingApi(ids: [String]) {
        guard let keyPair else {
            endFetch(ids: ids)
            return
        }

        Task { [weak self] in
            guard let self else { return }
            do {
                let filters = filtersCreator(ids)
                let events = try await MossApiService(keyPair: keyPair)
                    .queryEvents(filters: filters)
                // Remove successful events from the queue.
                for event in events {
                    self.handleEvent(event)
                }
                // This request is finished.
                self.endFetch(ids: ids)
            } catch {
                // The request failed; finish the request.
                MSLogger.error("❌❌ EventFetchQueue fetchUsingApi ids: \(ids), error: \(error)", category: .relay)
                // This request is finished.
                self.endFetch(ids: ids)
            }
        }
    }

    private func handleEvent(_ event: NostrEvent) {
        // Handle the received events.
        let id = getFetchIdBlock(event)
        // Remove successful events from the queue.
        remove(id: id)
        // Post the notification here.
        listener(event)
    }

    /// Because successful events are removed from the queue, only failed events are handled here.
    /// If the request count is greater than 2, the state changes to failed; otherwise it changes to waiting.
    private func endFetch(ids: [String]) {
        // TODO: Handle failed events
        queue.async { [weak self] in
            guard let self else { return }
            for id in ids {
                if let (_, times) = self.fetchQueue[id] {
                    if times > 2 {
                        self.fetchQueue[id] = (.failed, times)
                        // Call failedListener for ids whose requests failed.
                        self.failedListener?(id)
                    } else {
                        self.fetchQueue[id] = (.waiting, times)
                    }
                }
            }
            // Run fetchThrottle so that the .waiting entries above are requested again.
            self.fetchThrottle()
        }
    }
}
