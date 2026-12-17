//
//  EventsFetcher.swift
//  MOSS
//

import Combine
import MossClientCore
import Foundation
import MossNostrKit
import MossNostrKitRelay

public enum EventsFetcherError: LocalizedError {
    case relayConnect
    case emptyEvent
    case timeout
    case missingKeyPair
    /// The request failed.
    case apiError(Error)
    /// Unknown error.
    case unknown(Error)

    public var errorDescription: String? {
        switch self {
        case .relayConnect:
            return "Relay Connect Error"
        case .emptyEvent:
            return "Empty Event"
        case .timeout:
            return "Timeout"
        case .missingKeyPair:
            return "Missing KeyPair"
        case .apiError(let error):
            return "API Error - \(error.localizedDescription)"
        case .unknown(let error):
            return "Unknown Error - \(error.localizedDescription)"
        }
    }
}

/// Event fetching API. It does not subscribe continuously; by default it closes the subscription after 3s and returns the events received during that time.
/// Note: Do not run multiple fetches concurrently on the same instance, or the data will become inconsistent.
/// Creating a new instance for each fetch is recommended.
///
/// How fetch(filter:limit:completion:) differs from fetch(filters:completion:):
/// The former additionally requires a limit parameter and supports only a single filter.
/// The former sorts by createdAt in descending order and then returns only `limit` events in the final completion result.
/// The latter sorts by createdAt in descending order and returns all events.
/// For limit = 1 and data [3, 2, 1], fetch(filter:limit:completion:) returns [3], while fetch(filters:completion:) returns [3, 2, 1].
///
/// fetch(filter:limit:completion:) exists mainly for traversing history.
/// For example, with limit = 3, across data returned by multiple relays, relayA may return [3, 2, 1] and relayB may return [7, 6, 5], merging into [7, 6, 5, 3, 2, 1].
/// If 1 is recorded as the final result, [4] on the relayB server is skipped and history event [4] is missed.
/// If the result is limited to [7, 6, 5] with limit = 3, subsequent requests can traverse all history events using the until parameter.

/// Results are sorted by createdAt in descending order.
public class EventsFetcher {
    /// [NostrEvent] sorted by event.createdAt in descending order.
    public typealias EventCompletion = ((Result<[NostrEvent], EventsFetcherError>) -> Void)

    /// fetch retrieves events from the API or relays according to fetchMode; relay mode subscribes for 10 seconds by default.
    public static let DEFAULT_EOSE_TIMEOUT = 10.0
    internal var subId: SubscriptionId?
    internal var eoseTimeout: TimeInterval = DEFAULT_EOSE_TIMEOUT  // seconds

    internal var events: [NostrEvent] = []

    internal var eventsFetcherCancellable: AnyCancellable?
    internal var eoseEventCancellable: AnyCancellable?
    internal var dispatchTimer: Timer?
    internal var completion: EventCompletion?

    /// The total number of eose events received.
    var eoseRecievedCount = 0
    /// The number of eose events received that contain an error.
    var eoseErrorCount = 0

    var filters: [Filter]?
    var limit: Int?

    var keyPair: KeyPair? {
        RelayEnvironment.currentKeyPair
    }

    var customMode: RelayEventFetchMode?
    var fetchMode: RelayEventFetchMode {
        if let customMode {
            return customMode
        }

        if keyPair == nil {
            // When there is no custom mode and keyPair does not exist, ignore the remote configuration and use relay mode.
            return .relay
        }

        let remoteConfigFetchMode = RelayEnvironment.eventFetchMode
        return remoteConfigFetchMode
    }

    internal var _commonRelayPool: CommonRelayPool? {
        return RelayEnvironment.commonRelayPool()
    }

    public init(
        subId: SubscriptionId? = nil,
        eoseTimeout: TimeInterval = DEFAULT_EOSE_TIMEOUT,
        mode: RelayEventFetchMode? = nil
    ) {
        self.subId = subId
        self.eoseTimeout = eoseTimeout
        self.customMode = mode
    }

    // MARK: - Deinitialization
    deinit {
        removeObserver()
    }

    /// Suitable for one-off result scenarios.
    public func fetch(filters: [Filter], completion: @escaping EventCompletion) {
        Task {
            do {
                let events = try await fetchAsync(filters: filters)
                completion(.success(events))
            } catch {
                if let error = error as? EventsFetcherError {
                    completion(.failure(error))
                } else {
                    logError(error)
                    completion(.failure(.unknown(error)))
                }
            }
        }
    }

    /// Suitable for fetching history that depends on event.createdAt.
    /// The filter's limit can be omitted and passed through the second parameter, limit, instead.
    /// - Parameters:
    ///   - limit: The filter's limit; overrides the limit of the first parameter, filter.
    public func fetch(filters: [Filter], limit: Int, completion: @escaping EventCompletion) {
        self.limit = limit
        let _filters = filters.map {
            var f = $0
            f.limit = limit
            return f
        }
        fetch(filters: _filters, completion: completion)
    }

    public func fetchAsync(filters: [Filter]) async throws -> [NostrEvent] {
        switch fetchMode {
        case .api:
            return try await fetchUsingApi(filters: filters)
        case .relay:
            return try await fetchUsingRelay(filters: filters)
        }
    }

    public func fetchAsync(filters: [Filter], limit: Int) async throws -> [NostrEvent] {
        self.limit = limit
        let _filters = filters.map {
            var f = $0
            f.limit = limit
            return f
        }
        return try await fetchAsync(filters: _filters)
    }

    internal func limitEvents(_ events: [NostrEvent]) -> [NostrEvent] {
        // Sort events by event.createdAt in descending order.
        var value = events.sorted { $0.createdAt > $1.createdAt }
        // Take the `limit` most recent events.
        if let limit = self.limit {
            value = Array(value.prefix(limit))
        }
        // Reassign to avoid affecting the next request.
        self.limit = nil
        return value
    }

    internal func logError(_ error: Error) {
        MSLogger.error("❌❌ EventsFetcher subId: \(subId ?? "unknown"), filters: \(filters ?? []), error: \(error)", category: .relay)
    }

    internal func removeObserver() {
        completion = nil
        eventsFetcherCancellable?.cancel()
        eoseEventCancellable?.cancel()
        events.removeAll()
    }
}
