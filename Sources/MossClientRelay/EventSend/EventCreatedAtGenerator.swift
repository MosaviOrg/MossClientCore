//
//  EventCreatedAtGenerator.swift
//  MOSS
//

import Foundation
import MossKit

/// Generates monotonically increasing event timestamps within a chat.
final class EventCreatedAtGenerator {
    /// Records the last event timestamp assigned to each chat in the current process.
    private var lastCreatedAtMap: [String: Int64] = [:]
    /// Ensures that reading, computing, and updating timestamps happens atomically.
    private let createdAtLock = NSLock()

    /// Returns the next monotonically increasing event timestamp for the chat.
    func next(for chatId: String) -> Int64 {
        createdAtLock.lock()
        defer {
            createdAtLock.unlock()
        }

        let currentTimestamp = Int64(Date().currentTimestamp)
        clearCreatedAt(before: currentTimestamp)
        let lastCreatedAt = lastCreatedAtMap[chatId] ?? 0
        let createdAt = max(currentTimestamp, lastCreatedAt + 1)
        lastCreatedAtMap[chatId] = createdAt
        return createdAt
    }

    /// Removes records that are earlier than the current time and no longer affect timestamp generation.
    private func clearCreatedAt(before currentTimestamp: Int64) {
        lastCreatedAtMap = lastCreatedAtMap.filter { $0.value >= currentTimestamp }
    }
}
