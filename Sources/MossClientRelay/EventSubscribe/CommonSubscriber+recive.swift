//
//  CommonSubscriber+recive.swift
//  MOSS
//

import Foundation
import MossNostrKit

/// Subscribes to events sent to me.
extension CommonSubscriber {
    private var subName: String {
        return "recive"
    }

    /// Used for fetching history messages.
    public static func generateSubReceiveFilters(myPubkey: String, since: Int? = nil, until: Int? = nil) -> [Filter] {
        // Subscribe via the #p tag
        let kinds: [Int] = [
            // Message recall / deletion events
            EventKind.deletion.rawValue,
            // Burn-after-read ttl
            EventKind.burnAfterReadTTL.rawValue
        ]
        let filter1 = Filter(
            kinds: kinds,
            pubkeys: [myPubkey],
            since: since == nil ? nil : since! + 1,
            until: until
        )
        // Subscribe via the #d tag
        let filter2 = Filter(
            kinds: [
                // Friend requests
                EventKind.contactRelationship.rawValue
            ],
            identifier: [myPubkey],
            since: since == nil ? nil : since! + 1,
            until: until
        )
        return [filter1, filter2]
    }

    /// Called when subscribing.
    public static func generateSubReceiveFilters(myPubkey: String) -> [Filter] {
        // Subscribe via the #p tag
        let kinds: [Int] = [
            // Message recall / deletion events
            EventKind.deletion.rawValue,
            // Burn-after-read ttl
            EventKind.burnAfterReadTTL.rawValue
        ]
        let filter1 = Filter(
            kinds: kinds,
            pubkeys: [myPubkey],
            limit: 0
        )
        // Subscribe via the #d tag
        let filter2 = Filter(
            kinds: [
                // Friend requests
                EventKind.contactRelationship.rawValue
            ],
            identifier: [myPubkey],
            limit: 0
        )
        return [filter1, filter2]
    }

    /// Subscribes to events sent to me.
    public func subReceiveEvent(myPubkey: String) throws {
        queue.async { [weak self] in
            guard let self else { return }
            let filters = CommonSubscriber.generateSubReceiveFilters(myPubkey: myPubkey)
            self.setFilters(subName: subName, filters: filters)
            try? self.sub()
        }
    }
}
