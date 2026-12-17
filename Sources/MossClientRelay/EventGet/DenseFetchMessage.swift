//
//  DenseFetchMessage.swift
//  MOSS
//

import MossClientDB
import MossClientCore
import Foundation
import MossNostrKit

/// Fetches messages in parallel for the chat list in groups of ``BatchChatFetchLimit`` and groups them by chatId.
/// The grouped messages are handled by the listener.
public final class DenseFetchMessage {
    public typealias DenseFetchMessageListener = ([String: [MessageEvent]]) throws -> Void

    private let keyPair: KeyPair
    private let pubkey: String
    private var list: [ChatEntity] = []
    private var LIMIT: Int
    private var since: Int
    private var until: Int
    private var EOSE_TIMEOUT: Double
    // XXX: Temporary workaround
    public var scene: RelayEventPublisherData.From = .newestTask

    /// - Parameters:
    ///   - limit: The maximum number of messages to fetch per chatId.
    ///   - since: Uses the until from the previous query as since.
    public init(
        keyPair: KeyPair,
        list: [ChatEntity],
        since: Int,
        until: Int,
        limit: Int = 40,
        eoseTimeout: Double = 3.0
    ) {
        self.keyPair = keyPair
        self.list = list.sorted { $0.lastReadedAt > $1.lastReadedAt }
        self.pubkey = keyPair.publicKeyHex
        self.LIMIT = limit
        self.EOSE_TIMEOUT = eoseTimeout
        self.since = since
        self.until = until
    }

    public func execFetch(listener: @escaping DenseFetchMessageListener) async throws {
        try await fetchChatMessages(listener: listener)
    }

    /// Fetches chat groups with a fixed concurrency window and processes each group serially as soon as it completes.
    private func fetchChatMessages(listener: @escaping DenseFetchMessageListener) async throws {
        guard !list.isEmpty else {
            try listener([:])
            return
        }

        let concurrentCount = RelayEnvironment.batchChatFetchConcurrentCount

        try await withThrowingTaskGroup(of: [NostrEvent].self) { group in
            for _ in 0..<concurrentCount {
                try Task.checkCancellation()
                guard let filters = nextFilters() else {
                    break
                }
                addFetchTask(filters: filters, to: &group)
            }

            while let events = try await group.next() {
                try Task.checkCancellation()
                let data = groupEventsByChatId(events: events)
                try listener(data)

                try Task.checkCancellation()
                if let filters = nextFilters() {
                    addFetchTask(filters: filters, to: &group)
                }
            }
        }
    }

    /// Returns the filters for the next group of chats.
    private func nextFilters() -> [Filter]? {
        guard !list.isEmpty else {
            return nil
        }

        let count = min(RelayEnvironment.batchChatFetchLimit, list.count)
        let targets = list.prefix(count)
        list.removeFirst(count)
        MSLogger.info("DenseFetchMessage fetch list left count: \(list.count)", category: .relay)

        return generateFilters(chats: Array(targets))
    }

    /// Adds an independent group fetch task.
    private func addFetchTask(
        filters: [Filter],
        to group: inout ThrowingTaskGroup<[NostrEvent], Error>
    ) {
        group.addTask {
            return try await self.fetchAsync(filters: filters)
        }
    }

    /// Results are sorted by createdAt in descending order.
    private func fetchAsync(filters: [Filter]) async throws -> [NostrEvent] {
        // Parallel requests must use different subscription IDs so that responses and subscription closes do not interfere with each other.
        let subId = "\(String(describing: Self.self))-\(UUID().uuidString)"
        let mode: RelayEventFetchMode? = scene == .historyTask ? .api : nil
        let fetcher = EventsFetcher(subId: subId, eoseTimeout: self.EOSE_TIMEOUT, mode: mode)
        return try await fetcher.fetchAsync(filters: filters)
    }

    private func generateFilters(chats: [ChatEntity]) -> [Filter] {
        var filters: [Filter] = []

        for chat in chats {
            switch chat.type {
            case .dm:
                filters.append(contentsOf: generateDirectMessageFilters(for: chat))
            case .channel:
                break
            case .group:
                filters.append(contentsOf: generateGroupMessageFilters(for: chat))
            case .team:
                break
            }
        }

        return filters
    }

    /// Builds the filters for direct messages (DM).
    private func generateDirectMessageFilters(for chat: ChatEntity) -> [Filter] {
        let filters = GetDirectMessage.createFilters(
            myPubkey: pubkey,
            counterpartyPubkey: chat.id,
            since: Int64(since),
            until: Int64(until),
            limit: LIMIT
        )

        return filters
    }

    /// Builds the filters for group chats.
    private func generateGroupMessageFilters(for chat: ChatEntity) -> [Filter] {
        var genPubkeys: [String] = []
        if scene == .newestTask {
            // Fetch only the current message's genkey and the genkeys whose createdAt is earlier than the current message's genkey.
            let genkeys = GroupKeyOpr.shared.findAroundInsertedAt(id: chat.id, insertedAt: since)
            genPubkeys = genkeys.map { $0.pubkey }
        } else {
            // When fetching history on first login, use only the 30 most recent genkeys.
            let genkeyLimit = 30
            var genkeys = GroupKeyOpr.shared.findGenkeys(id: chat.id)
            genkeys = Array(genkeys.prefix(genkeyLimit))
            genPubkeys = genkeys.map { $0.pubkey }
        }

        let filters = GetGroupMessage.createFilters(
            genPubkeys: genPubkeys,
            since: Int64(since),
            until: Int64(until),
            limit: LIMIT,
            from: scene
        )

        return filters
    }

    /// Groups events by chatId, then takes the first 20 items.
    private func groupEventsByChatId(events: [NostrEvent]) -> [String: [MessageEvent]] {
        var group: [String: [MessageEvent]] = [:]
        for event in events {
            if let msg = event as? MessageEvent,
               let chatId = msg.getChatId(myPubkey: pubkey) {
                // Direct messages, plus related messages sent by the group chat server
                if group[chatId, default: []].count < LIMIT {
                    group[chatId, default: []].append(msg)
                }
            } else if let giftWrap = event as? GiftWrapEvent,
                      let rumor = GiftWrapEventHandler.unwrapEvent(giftWrap),
                      let gmEvent = GiftWrapEventHandler.parseToGroupMessageEvent(rumor),
                      let chatId = gmEvent.getChatId(myPubkey: pubkey) {
                // Save the mapping between giftWrap and rumor.
                GiftWrapEventHandler.recordGiftWrapEventIfNeeded(rumor: rumor, event: giftWrap)
                // Group messages
                // The rumor must be decrypted first to obtain the chatId.
                if group[chatId, default: []].count < LIMIT {
                    group[chatId, default: []].append(gmEvent)
                }
            }
        }
        return group
    }
}
