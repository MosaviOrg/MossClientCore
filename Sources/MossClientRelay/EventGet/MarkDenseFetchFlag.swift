//
//  MarkDenseFetchFlag.swift
//  MOSS
//

import MossClientDB
import Foundation
import MossNostrKit

/// Marks S and E on events fetched via DenseFetch,
/// and clears overlapping marks.
public final class MarkDenseFetchFlag {

    public init() {}

    private var messageOpr: MessageOpr {
        MessageOpr.shared
    }

    /// Marks S and E, clears overlapping marks, and returns new data not present in the database.
    /// - Parameter messages: Sorted by createdAt in descending order.
    /// - Parameter diff: Whether to exclude data already in the database from the result. true: return only data not in the database; false: return all data.
    /// - Returns: Sorted by createdAt in descending order.
    public func markFetchFlag(messages: [MessageEvent], diff: Bool = true) -> [(event: MessageEvent, extra: MessageExtra?)] {
        // Query existing data from the database.
        let ids = messages.map { $0.id }
        let dbMessages = messageOpr.findOriginal(ids: ids)
        clearFetchFlag(dbMessages: dbMessages, messages: messages)

        let dbMessageIds = Set(dbMessages.map { $0.id })

        // New data
        var newMessages: [(event: MessageEvent, extra: MessageExtra?)] = []
        for (i, msg) in messages.enumerated() {
            // Exclude data that already exists.
            if diff, dbMessageIds.contains(msg.id) {
                continue
            }

            var extra: MessageExtra?
            if i == 0, dbMessageIds.contains(msg.id) == false {
                // If this is the first item, i.e. the one with the largest createdAt,
                // mark fetchFlag as E.
                extra = MessageExtra(fetchFlag: .end)
            } else if i == messages.count - 1, dbMessageIds.contains(msg.id) == false {
                // If this is the last item, i.e. the one with the smallest createdAt,
                // mark fetchFlag as S.
                extra = MessageExtra(fetchFlag: .start)
            }

            newMessages.append((event: msg, extra: extra))
        }
        return newMessages
    }

    /// Clears the marks on data in the database.
    private func clearFetchFlag(dbMessages: [MessageEntity], messages: [MessageEvent]) {
        var dbMessages = dbMessages
        // If two S-marked messages overlap, keep the mark in the database.
        let s1 = dbMessages.first { $0.extra?.fetchFlag == .start }
        let s2 = messages.last
        if let s1, let s2, s1.id == s2.id {
            // Remove s1 from dbMessages so it is not cleared in the loop below.
            dbMessages.removeAll { $0.id == s1.id }
        }

        // Take the data that has a fetchFlag
        // and update it to nil.
        for el in dbMessages {
            if var extra = el.extra, extra.fetchFlag != nil {
                extra.fetchFlag = nil
                try? messageOpr.updateExtra(id: el.id, extra: extra)
            }
        }
    }
}
