//
//  RelayEventPublisher.swift
//  MossClientRelay
//

import Combine
import Foundation
import MossNostrKit

public struct RelayEventPublisherData {
    public enum From {
        /// Events from commonSubscriber subscriptions.
        case commonSubscriber
        /// Events fetched by historyTask.
        case historyTask
        /// Events fetched by newestTask.
        case newestTask
        /// Events sent by myself.
        case sendEvent
        /// Events from loading history via loadmore.
        case loadmore
        /// Events obtained from the GroupHelper class.
        case groupHelper
        /// Events obtained from the API.
        case fromAPI
        /// Events obtained from fetchQueue.
        case fetchQueue
        /// Events re-migrated after a version upgrade.
        case versionUpgrade
        /// Events obtained from groupService.
        case groupService
        /// Events obtained from channelService.
        case channelService
        /// Events obtained from the channel aggregate subscription.
        case channelAggregateSubscriber
    }

    public var event: NostrEvent
    /// The event source.
    public var from: From

    public init(event: NostrEvent, from: From) {
        self.event = event
        self.from = from
    }
}

/// Exposes relay events received via subscriptions to upper layers.
public class RelayEventPublisher {
    public static let shared = RelayEventPublisher()

    @Published public private(set) var metadataSubscribeEvents = PassthroughSubject<RelayEventPublisherData, Never>()
    /// Contact relationship events.
    @Published public private(set) var contactRelationshipSubscribeEvents = PassthroughSubject<RelayEventPublisherData, Never>()
    /// Contact extended attribute events.
    @Published public private(set) var chatExtAttrSubscribeEvents = PassthroughSubject<RelayEventPublisherData, Never>()
    /// Chat messages.
    @Published public private(set) var messageSubscribeEvents = PassthroughSubject<RelayEventPublisherData, Never>()
    /// Deletion events.
    @Published public private(set) var deletionSubscribeEvents = PassthroughSubject<RelayEventPublisherData, Never>()
    /// Gift wrap events.
    @Published public private(set) var giftWrapSubscribeEvents = PassthroughSubject<RelayEventPublisherData, Never>()
    /// Group member alias events.
    @Published public private(set) var groupAliasSubscribeEvents = PassthroughSubject<RelayEventPublisherData, Never>()
    /// Burn-after-read ttl events.
    @Published public private(set) var burnAfterReadTTLEventSubscribeEvents = PassthroughSubject<RelayEventPublisherData, Never>()

    private init() {}

    /// Sends events in batches.
    public func send(_ events: [NostrEvent], from: RelayEventPublisherData.From) {
        guard !events.isEmpty else { return }
        for event in events {
            send(event, from: from)
        }
    }

    /// Dispatches events to the corresponding PassthroughSubject by kind.
    public func send(_ event: NostrEvent, from: RelayEventPublisherData.From) {
        let data = RelayEventPublisherData(event: event, from: from)
        switch event.kind {
        case EventKind.metadata:
            metadataSubscribeEvents.send(data)
        case EventKind.contactRelationship:
            contactRelationshipSubscribeEvents.send(data)
        case EventKind.chatExtAttr:
            chatExtAttrSubscribeEvents.send(data)
        case EventKind.directMessage, EventKind.voiceCallMsg, EventKind.groupVoiceCallMsg, EventKind.burnAfterReadMsg, EventKind.groupBARServerMsg, EventKind.channelMessage:
            messageSubscribeEvents.send(data)
        case EventKind.deletion:
            deletionSubscribeEvents.send(data)
        case EventKind.giftWrap:
            giftWrapSubscribeEvents.send(data)
        case EventKind.burnAfterReadTTL:
            burnAfterReadTTLEventSubscribeEvents.send(data)
        default:
            break
        }
    }
}
