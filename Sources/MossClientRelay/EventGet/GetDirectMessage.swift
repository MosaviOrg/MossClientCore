//
//  GetDirectMessage.swift
//  MOSS
//

import Foundation
import MossNostrKit

/// Fetches the message history of a direct chat.
public final class GetDirectMessage: EventsFetcher {
    public typealias DirectMessageCompletion = ((Result<[MessageEventOfDM], EventsFetcherError>) -> Void)

    /// Fetches direct messages whose createdAt is earlier than until.
    public func get(
        myPubkey: String,
        counterpartyPubkey: String,
        since: Int64? = nil,
        until: Int64,
        limit: Int = 20,
        completion: @escaping DirectMessageCompletion
    ) {
        let filters = Self.createFilters(
            myPubkey: myPubkey,
            counterpartyPubkey: counterpartyPubkey,
            since: since ?? 0,
            until: until
        )
        super.fetch(filters: filters, limit: limit) { result in
            switch result {
            case .success(let events):
                let msgEvents = events.compactMap { $0 as? MessageEventOfDM }
                completion(.success(msgEvents))
            case .failure(let error):
                completion(.failure(error))
            }

        }
    }

    /// Fetches direct messages whose createdAt is earlier than until.
    public func getAsync(
        myPubkey: String,
        counterpartyPubkey: String,
        since: Int64? = nil,
        until: Int64,
        limit: Int = 20
    ) async throws -> [MessageEventOfDM] {
        let filters = Self.createFilters(
            myPubkey: myPubkey,
            counterpartyPubkey: counterpartyPubkey,
            since: since ?? 0,
            until: until
        )
        let events = try await super.fetchAsync(filters: filters, limit: limit)
        let msgEvents = events.compactMap { $0 as? MessageEventOfDM }
        return msgEvents
    }

    public static func createFilters(
        myPubkey: String,
        counterpartyPubkey: String,
        since: Int64 = 0,
        until: Int64,
        limit: Int? = nil
    ) -> [Filter] {
        let filter1 = Filter(
            authors: [myPubkey],
            kinds: [
                EventKind.directMessage.rawValue,
                // Burn-after-read messages
                EventKind.burnAfterReadMsg.rawValue
            ],
            pubkeys: [counterpartyPubkey],
            since: since == 0 ? nil : Int(since),
            until: Int(until),
            limit: limit
        )

        let filter2 = Filter(
            // Excludes voice call messages sent by the server
            authors: [counterpartyPubkey],
            kinds: [
                EventKind.directMessage.rawValue,
                // Burn-after-read messages
                EventKind.burnAfterReadMsg.rawValue
            ],
            pubkeys: [myPubkey],
            since: since == 0 ? nil : Int(since),
            until: Int(until),
            limit: limit
        )

        let externalIdentifier = NostrUtils.sortedJoinedHash([myPubkey, counterpartyPubkey])
        let filter3 = Filter(
            // Voice call messages between both parties
            kinds: [EventKind.voiceCallMsg.rawValue],
            externalIdentifier: [externalIdentifier],
            since: since == 0 ? nil : Int(since),
            until: Int(until),
            limit: limit
        )
        let filters = [filter1, filter2, filter3]
        return filters
    }
}
