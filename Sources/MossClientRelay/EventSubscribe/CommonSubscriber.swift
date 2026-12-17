//
//  CommonSubscriber.swift
//  MOSS
//

import MossClientDB
import Combine
import Foundation
import MossNostrKit
import MossNostrKitRelay

/**
 * Subscribes to events from the relay channel using the generic RelayPoolProtocol.
 * Extends EventSubscriber to subscribe to most event kinds; received data is delivered to RelayEventPublisher.
 * To reduce the number of subscriptions, all features that can be distinguished by kind are subscribed together in CommonSubscriber.
 * This way, even with the same sub id, events of different kinds can be dispatched to different feature modules.
 *
 * Data can be obtained from RelayEventPublisher.
 *
 * since may be omitted on the user's first sign-up/login, but afterwards the created_at of the last received event must be passed; otherwise duplicate events may be received.
 *
 * When the user logs out, call unsubscribe to cancel all subscriptions.
 *
 * Steps to add a new subscription:
 * 1. Extend CommonSubscriber with a new sub method, along with its filter, since, and subName.
 * 2. Add a new PassthroughSubject in RelayEventPublisher, and dispatch events by event.kind in the send method.
 * 3. (Optional) Handle the new event in RelayEventHandler.
 * 4. Call the sub method added in step 1 from RelayClient's startSubscribeEvent() method.
 *
 */

public class CommonSubscriber: EventSubscriber {
    typealias SubscribeName = String

    static let subId = "common-subscriber"

    private var eventListener: AnyCancellable?
    private var relayStateListener: AnyCancellable?

    private var _commonRelayPool: CommonRelayPool? {
        return RelayEnvironment.commonRelayPool()
    }

    private var since: Int = 0

    internal let queue = DispatchQueue(label: "com.commonSubscriber.queue")

    // MARK: - Initialization
    public init() {
        super.init(subId: CommonSubscriber.subId)
        observeEvents()
        observeRelayState()
    }

    deinit {
        eventListener?.cancel()
        relayStateListener?.cancel()
    }

    /// Records published events so the common subscription does not process locally sent events twice.
    public static func recordPublishedEvent(eventId: String) {
        RelayEnvironment.commonRelayPool()?.recordPublishedEvent(
            subscriptionId: subId,
            eventId: eventId
        )
    }

    /// Does not subscribe if _since is less than the current since.
    func shouldSubscribe(_ _since: Int) -> Bool {
        if _since < since {
            return false
        } else {
            since = _since
            return true
        }
    }

    // MARK: - Private Methods
    internal var subFilters: [SubscribeName: [Filter]] = [:]
    internal func sub() throws {
        let filters = self.subFilters.flatMap { $0.value }
        if filters.isEmpty {
            return
        }

        try subscribe(filters: filters)
    }

    func setFilters(subName: String, filters: [Filter]) {
        subFilters[subName] = filters
    }

    /// Receives events for the current subscription, used to update since and dispatch to RelayEventPublisher.
    private func observeEvents() {
        guard eventListener == nil else { return }
        guard let commonRelayPool = _commonRelayPool else { return }

        eventListener = commonRelayPool.subscribeEvents.filter { relayEvent in
            return relayEvent.subscriptionId == CommonSubscriber.subId
        }.map {
            $0.event
        }.sink { event in
            // Events can be dispatched by kind here.
            RelayEventPublisher.shared.send(event, from: .commonSubscriber)
        }
    }

    /// After a relay reconnects successfully, resubscribes on the reconnected relay.
    private func observeRelayState() {
        guard relayStateListener == nil else { return }
        guard let commonRelayPool = _commonRelayPool else { return }

        relayStateListener = commonRelayPool.relayStateChanged.sink { [weak self] relay in
            guard let self else { return }
            if relay.state == .connected {
                try? self.reSubscribe(on: relay)
            }
        }
    }
}
