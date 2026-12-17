//
//  EventsFetcher+Api.swift
//  MOSS
//

import MossClientNet
import MossNostrKit

extension EventsFetcher {
    func fetchUsingApi(filters: [Filter]) async throws -> [NostrEvent] {
        guard let keyPair else {
            logError(EventsFetcherError.missingKeyPair)
            throw EventsFetcherError.missingKeyPair
        }
        self.filters = filters

        do {
            let events = try await MossApiService(keyPair: keyPair)
                .queryEvents(filters: filters)
            return limitEvents(events)
        } catch let error as EventsFetcherError {
            throw error
        } catch {
            logError(error)
            throw EventsFetcherError.apiError(error)
        }
    }

}
