//
//  ChannelAggregateSubscriber.swift
//  MOSS
//

import Combine
import Foundation
import MossNostrKit
import MossNostrKitRelay

/// Channel aggregate subscription; the subscription scope is controlled by the server based on the subId and user identity.
public final class ChannelAggregateSubscriber: EventSubscriber {
    private(set) static var activeSubId: String?

    private var eventListener: AnyCancellable?
    private var relayStateListener: AnyCancellable?

    private var _commonRelayPool: CommonRelayPool? {
        return RelayEnvironment.commonRelayPool()
    }

    // MARK: - Initialization
    public init() {
        let subId = "channel-agg-\(UUID().uuidString)"
        super.init(subId: subId)
        Self.activeSubId = subId
        observeEvents()
        observeRelayState()
    }

    deinit {
        if Self.activeSubId == subId {
            Self.activeSubId = nil
        }
        eventListener?.cancel()
        relayStateListener?.cancel()
    }

    // MARK: - Public Methods
    public func subChannel() throws {
        // An empty filter maps to {} in the relay payload; channel rules are controlled by server-side aggregation.
        try subscribe(filters: [Filter()])
    }

    public static func recordPublishedEvent(eventId: String) {
        guard let activeSubId else { return }
        RelayEnvironment.commonRelayPool()?.recordPublishedEvent(
            subscriptionId: activeSubId,
            eventId: eventId
        )
    }

    // MARK: - Private Methods
    private func observeEvents() {
        guard eventListener == nil else { return }
        guard let commonRelayPool = _commonRelayPool else { return }

        eventListener = commonRelayPool.subscribeEvents.filter { [weak self] relayEvent in
            guard let self else { return false }
            return relayEvent.subscriptionId == self.subId
        }.map {
            $0.event
        }.sink { event in
            RelayEventPublisher.shared.send(event, from: .channelAggregateSubscriber)
        }
    }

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
