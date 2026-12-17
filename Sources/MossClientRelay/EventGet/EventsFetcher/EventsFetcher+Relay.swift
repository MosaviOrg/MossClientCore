//
//  EventsFetcher+Relay.swift
//  MOSS
//

import Combine
import MossClientCore
import Foundation
import MossNostrKit
import MossNostrKitRelay

private enum DispatchBy {
    case eose
    case timeout
}

extension EventsFetcher {
    /// Suitable for one-off result scenarios.
    func fetchUsingRelay(filters: [Filter]) async throws -> [NostrEvent] {
        return try await withCheckedThrowingContinuation { continuation in
            fetchUsingRelayWithBlock(filters: filters) { result in
                switch result {
                case .success(let events):
                    continuation.resume(returning: events)
                case .failure(let error):
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    internal func fetchUsingRelayWithBlock(filters: [Filter], completion: @escaping EventCompletion) {
        guard let relayPool = _commonRelayPool?.relayPool else {
            MSLogger.error("❌❌ EventsFetcher fetch but no relayPool", category: .relay)
            completion(.failure(.relayConnect))
            return
        }
        self.completion = completion
        self.filters = filters

        let subId = self.subId ?? UUID().uuidString
        self.subId = subId

        observeEvents()
        observeEose()

        if ProcessInfo.processInfo.environment["ENABLE_RELAY_MESSAGE_LOG"] == "1" {
            MSLogger.info("⏩️⏩️ EventsFetcher fetch: \(subId), with: \(filters)", category: .relay)
        }
        relayPool.subscribe(with: filters, subscriptionId: subId)

        dispatch()
    }

    private func observeEvents() {
        eventsFetcherCancellable = _commonRelayPool?.subscribeEvents.filter { [weak self] relayEvent in
            guard let self else { return false }
            // subscribeEvents delivers events from all different subscriptions;
            // only accept events for the current subscription.
            return relayEvent.subscriptionId == self.subId
        }
        .sink(receiveValue: { [weak self] event in
            guard let self else { return }
            self.events.append(event.event)
        })
    }

    /// Listens for eose events and returns the results as soon as all relays have returned eose.
    private func observeEose() {
        eoseEventCancellable = _commonRelayPool?.didEoseEvent.filter { [weak self] eoseEvent in
            guard let self else { return false }
            return eoseEvent.subscriptionId == self.subId
        }.sink(receiveValue: { [weak self] eoseEvent in
            guard let self else { return }
            eoseRecievedCount += 1
            // Count errors
            if eoseEvent.error != nil {
                eoseErrorCount += 1
            }
            // Once the number of eose events is at least the number of available relays, return the results immediately.
            let connectableRelayCount = self._commonRelayPool?.relayPool?.connectableRelayCount ?? 0
            if eoseRecievedCount >= connectableRelayCount {
                self.dispatchImmediately(by: .eose)
            }
        })
    }

    /// Returns the subscribed events after a certain amount of time.
    private func dispatch() {
        let dispatchTimer = Timer(timeInterval: eoseTimeout, repeats: false) { [weak self] _ in
            guard let self else { return }

            self.dispatchImmediately(by: .timeout)
        }
        self.dispatchTimer = dispatchTimer
        RunLoop.main.add(dispatchTimer, forMode: .common)
    }

    /// Returns the subscribed events immediately and cancels the timer.
    private func dispatchImmediately(by dispatchBy: DispatchBy) {
        // Clean up and cancel the timer.
        self.dispatchTimer?.invalidate()
        self.dispatchTimer = nil

        // Sort events by event.createdAt in descending order.
        let value = limitEvents(events)

        if dispatchBy == .eose {
            // Enough eose events were received to trigger the return.
            // Return success even if the event list is empty.
            if eoseRecievedCount > eoseErrorCount {
                // Results returned before the timeout and at least one relay subscribed successfully.
                completion?(.success(value))
            } else {
                // Although results returned before the timeout, almost all relays returned errors, so this is also treated as a fetch failure.
                completion?(.failure(.relayConnect))
            }
        } else {
            // Timeout
            logError(EventsFetcherError.timeout)
            completion?(.failure(.timeout))
            // if events.count > 0 {
            //     // Timed out with data returned
            //     completion?(.success(value))
            // } else {
            //     // Timed out with no data returned
            //     completion?(.failure(.timeout))
            // }
        }

        // Remove the listener.
        self.removeObserver()

        // Close the subscription.
        guard let subId else { return }
        let relayPool = _commonRelayPool?.relayPool
        relayPool?.closeSubscription(with: subId)
    }
}
