//
//  CommonSubscriber+DirectMessage.swift
//  MOSS
//

import Foundation
import MossNostrKit

/// Subscribes to direct messages.
extension CommonSubscriber {
    private var subName: String {
        return "directMessage"
    }

    public static func generateSubDirectMessageFilters(
        myPubkey: String
    ) -> [Filter] {
        // Events sent by me
        let filter1 = Filter(
            authors: [myPubkey],
            kinds: [
                EventKind.directMessage.rawValue,
                // Burn-after-read messages
                EventKind.burnAfterReadMsg.rawValue
            ],
            limit: 0
        )
        // Events sent to me
        let filter2 = Filter(
            kinds: [
                EventKind.directMessage.rawValue,
                // Voice call messages
                EventKind.voiceCallMsg.rawValue,
                // Burn-after-read messages
                EventKind.burnAfterReadMsg.rawValue
            ],
            pubkeys: [myPubkey],
            limit: 0
        )
        return [filter1, filter2]
    }

    public func subDirectMessage(myPubkey: String) throws {
        queue.async { [weak self] in
            guard let self else { return }
            let filters = CommonSubscriber.generateSubDirectMessageFilters(myPubkey: myPubkey)
            self.setFilters(subName: subName, filters: filters)
            try? self.sub()
        }
    }
}
