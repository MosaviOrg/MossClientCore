//
//  GetChannelMessage.swift
//  MOSS
//

import Foundation
import MossNostrKit

/// Fetches channel chat messages.
public final class GetChannelMessage: EventsFetcher {
    /// Fetches channel messages whose createdAt is earlier than until.
    public func getAsync(
        channelId: String,
        since: Int64? = nil,
        until: Int64,
        limit: Int = 20
    ) async throws -> [MessageEventOfChannel] {
        let filters = Self.createFilters(
            channelId: channelId,
            since: since ?? 0,
            until: until,
            limit: limit
        )
        let events = try await fetchAsync(filters: filters, limit: limit)
        return events.compactMap { $0 as? MessageEventOfChannel }
    }

    public static func createFilters(
        channelId: String,
        since: Int64 = 0,
        until: Int64,
        limit: Int? = nil
    ) -> [Filter] {
        let filter = Filter(
            kinds: [
                EventKind.channelMessage.rawValue
            ],
            pubkeys: [channelId],
            since: since == 0 ? nil : Int(since),
            until: until == 0 ? nil : Int(until),
            limit: limit
        )
        return [filter]
    }
}
