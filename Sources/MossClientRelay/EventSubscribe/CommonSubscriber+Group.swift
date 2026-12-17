//
//  CommonSubscriber+Group.swift
//  MOSS
//

import MossClientDB
import Foundation
import MossNostrKit

/// Subscribes to group messages.
extension CommonSubscriber {
    private var subName: String {
        return "group"
    }
    static var groupKeyOpr: GroupKeyOpr {
        return GroupKeyOpr.shared
    }

    public static func generateSubGroupFilters(
        myPubkey: String
    ) -> [Filter] {
        // Subscribe to messages
        let genPubkeys = groupKeyOpr.findGenPubkeys()

        let k = [
            // Messages
            String(EventKind.groupMessage.rawValue),
            // Burn-after-read messages
            String(EventKind.groupBARMessage.rawValue)
        ]

        let filter = Filter(
            kinds: [
                EventKind.giftWrap.rawValue
            ],
            pubkeys: genPubkeys,
            k: k,
            limit: 0
        )

        let filter2 = Filter(
            kinds: [
                // Group message recall events
                EventKind.deletion.rawValue,
                // Group burn-after-read messages sent by the server
                EventKind.groupBARServerMsg.rawValue
            ],
            pubkeys: genPubkeys,
            limit: 0
        )

        if genPubkeys.count > 0 {
            return [filter, filter2]
        } else {
            return []
        }
    }

    public func subGroup(myPubkey: String) throws {
        queue.async { [weak self] in
            guard let self else { return }
            let filters = CommonSubscriber.generateSubGroupFilters(myPubkey: myPubkey)
            if filters.isEmpty {
                return
            }
            self.setFilters(subName: subName, filters: filters)
            try? self.sub()
        }
    }
}
