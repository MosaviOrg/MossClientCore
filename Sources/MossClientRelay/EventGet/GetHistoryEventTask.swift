//
//  GetHistoryEventTask.swift
//  MOSS
//

import Foundation
import MossKit
import MossNostrKit

/// The base task for paging backward through relay history events.
open class GetHistoryEventTask {
    let MAX_RETRY_TIMES = 3
    let LIMIT = 500
    let EOSE_TIMEOUT = 30.0

    private var lock = NSLock()
    private var _isRunning = false
    private var isRunning: Bool {
        get {
            lock.lock()
            defer {
                lock.unlock()
            }
            return _isRunning
        }
        set {
            lock.lock()
            defer {
                lock.unlock()
            }
            _isRunning = newValue
        }
    }

    private(set) var subId: String?
    private(set) var filters: [Filter]
    public private(set) var until: Int

    /// Receives the events fetched for each page.
    public var completion: (([NostrEvent]) -> Void)?

    private var retryTimes: Int = 0

    public init(
        subId: String?,
        filters: [Filter],
        until: Int? = nil,
        allCompleted: (() -> Void)? = nil
    ) {
        self.filters = filters
        self.until = until ?? Date().currentTimestamp
        self.subId = subId
    }

    func getEvents() async throws -> [NostrEvent] {
        let filters = self.filters.map({
            var f = $0
            f.until = until
            return f
        })
        let fetcher = EventsFetcher(subId: subId, eoseTimeout: self.EOSE_TIMEOUT, mode: .api)
        let events = try await fetcher.fetchAsync(filters: filters, limit: self.LIMIT)

        return events
    }

    /// Returns whether the task has exhausted its retries.
    public func isCompleted() -> Bool {
        if retryTimes >= self.MAX_RETRY_TIMES {
            return true
        }
        return false
    }

    /// Keeps fetching history events until the task completes.
    public func run() async {
        if isRunning {
            return
        }
        isRunning = true
        await execAsync()
        isRunning = false
    }

    private func execAsync() async {
        var shouldContinue = true
        while shouldContinue {
            do {
                let events = try await getEvents()
                if events.count > 0 {
                    let lastEvent = events.last!
                    let nextUntil = Int(lastEvent.createdAt)
                    if nextUntil < until {
                        until = nextUntil
                        retryTimes = 0
                    } else {
                        until = nextUntil - 1
                    }
                } else {
                    // Processing complete.
                    retryTimes += MAX_RETRY_TIMES
                }
                completion?(events)
            } catch {
                retryTimes += 1
                completion?([])
            }

            let done = self.isCompleted()

            shouldContinue = !done
        }
    }
}
