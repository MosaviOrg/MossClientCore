//
//  CommonSubscriber+Send.swift
//  MOSS
//

import Foundation
import MossNostrKit

/// Subscribes to events sent by myself.
extension CommonSubscriber {
    private var subName: String {
        return "send"
    }

    public static func generateSubSendFilters(myPubkey: String, since: Int? = nil, until: Int? = nil) -> [Filter] {
        let filter1 = Filter(
            authors: [myPubkey],
            kinds: [
                // User metadata.
                EventKind.metadata.rawValue,
                // Friend requests
                EventKind.contactRelationship.rawValue,
                // Contact attributes
                EventKind.chatExtAttr.rawValue,
                // Message recall / deletion events
                EventKind.deletion.rawValue,
                // Burn-after-read ttl
                EventKind.burnAfterReadTTL.rawValue
            ],
            since: since == nil ? nil : since! + 1,
            until: until
        )
        return [filter1]
    }
    public static func generateSubSendFilters(myPubkey: String) -> [Filter] {
        let filter1 = Filter(
            authors: [myPubkey],
            kinds: [
                // User metadata.
                EventKind.metadata.rawValue,
                // Friend requests
                EventKind.contactRelationship.rawValue,
                // Contact attributes
                EventKind.chatExtAttr.rawValue,
                // Message recall / deletion events
                EventKind.deletion.rawValue,
                // Burn-after-read ttl
                EventKind.burnAfterReadTTL.rawValue
            ],
            limit: 0
        )
        return [filter1]
    }

    /// Subscribes to events sent by me.
    public func subSendEvent(myPubkey: String, since: Int? = nil) throws {
        queue.async { [weak self] in
            guard let self else { return }
            let filters = CommonSubscriber.generateSubSendFilters(myPubkey: myPubkey)
            self.setFilters(subName: subName, filters: filters)
            try? self.sub()
        }
    }
}
