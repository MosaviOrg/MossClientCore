//
//  MossApiService+Relay.swift
//  MossClientRelay
//

import MossClientNet
import MossNostrKit

extension MossApiService {
    func queryEvents(filters: [Filter]) async throws -> [NostrEvent] {
        let api = MossRelayApi(type: .queryEvents(filters: filters))
        let data: [NostrEvent] = try await fetchData(api)

        // These events come over HTTP, not from a relay: verify id and signature before use.
        let events = FetchedEventFilter.validEvents(data, source: "queryEvents")
            .map { $0.convertToSubEvent() }

        return events
    }
}
