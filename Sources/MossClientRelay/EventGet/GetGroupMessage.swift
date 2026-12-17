//
//  GetGroupMessage.swift
//  MOSS
//

import Foundation
import MossNostrKit

/// Fetches group chat messages.
public final class GetGroupMessage: EventsFetcher {
    /// Fetches direct messages whose createdAt is earlier than until.
    public func getAsync(
        genPubkeys: [String],
        since: Int64? = nil,
        until: Int64,
        limit: Int = 20,
        from: RelayEventPublisherData.From
    ) async throws -> [NostrEvent] {
        let filters = Self.createFilters(
            genPubkeys: genPubkeys,
            since: since ?? 0,
            until: until,
            from: from
        )
        let data = try await fetchAsync(filters: filters, limit: limit)
        return data
    }

    public static func createFilters(
        genPubkeys: [String],
        since: Int64 = 0,
        until: Int64,
        limit: Int? = nil,
        from: RelayEventPublisherData.From
    ) -> [Filter] {
        let k: [String] = [
            // Group messages
            String(EventKind.groupMessage.rawValue),
            String(EventKind.groupBARMessage.rawValue)
        ]

        let filter1 = Filter(
            kinds: [EventKind.giftWrap.rawValue],
            pubkeys: genPubkeys,
            k: k,
            since: since == 0 ? nil : Int(since),
            until: until == 0 ? nil : Int(until),
            limit: limit
        )

        let filter2 = Filter(
            // Includes voice call messages sent by the server
            kinds: [
                EventKind.groupVoiceCallMsg.rawValue,
                EventKind.groupBARServerMsg.rawValue
            ],
            pubkeys: genPubkeys,
            since: since == 0 ? nil : Int(since),
            until: until == 0 ? nil : Int(until),
            limit: limit
        )

        let filters = [filter1, filter2]
        return filters
    }
}
