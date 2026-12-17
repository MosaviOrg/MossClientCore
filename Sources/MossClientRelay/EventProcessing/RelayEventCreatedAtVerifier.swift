//
//  RelayEventCreatedAtVerifier.swift
//  MossClientRelay
//

import Foundation
import MossClientCore
import MossClientDB
import MossKit

/// When fetching an event from multiple relays, the same event may arrive with newer data first and older data later.
/// Recording the created_at per event unqiueID ensures the client only uses the latest data.
public class RelayEventCreatedAtVerifier {
    /// Relay reuses the persistence model defined by Database, keeping dependencies pointing from upper layers to lower layers.
    public typealias VerifyId = CreatedAtVerifierOpr.VerifyId
    public typealias VerifyData = CreatedAtVerifierOpr.VerifyData

    private var opr = CreatedAtVerifierOpr.shared
    private var store: [VerifyId: VerifyData] = [:]

    public init() {}

    /// Returns true if the current event's creation time is newer than the one in the store; otherwise returns false.
    ///   - id: The VerifyId identifying the data; for replaceable events, the value of the a tag is recommended.
    public func verify(id: VerifyId, createdAt nextCreatedAt: Int64, data: Codable? = nil) -> Bool {
        // If the store already has data for this id
        // and its creation time is greater than or equal to next, return false.
        if let oldData = getOldData(id), oldData.createdAt >= nextCreatedAt {
            return false
        } else {
            // Otherwise, save the data to the store.
            let newData = VerifyData(createdAt: nextCreatedAt, data: data?.toJsonString())

            store[id] = newData
            saveInDb(id: id, data: newData)
            return true
        }
    }

    // MARK: Private Methods

    private func saveInDb(id: VerifyId, data: VerifyData) {
        // Save the data in the store to the database.
        do {
            try opr.upsert(name: id, value: data)
        } catch {
            MSLogger.error(
                "RelayEventCreatedAtVerifier saveInCache encode error: \(error)",
                category: .relay
            )
        }
    }

    private func getDbData(id: VerifyId) -> VerifyData? {
        // Fetch data from the database.
        let data: VerifyData? = opr.findByName(name: id)
        return data
    }

    /// Gets data from the cache; if absent, loads it from the database and saves it to the cache.
    private func getOldData(_ id: VerifyId) -> VerifyData? {
        // Get data from the cache.
        if let data = store[id] {
            return data
        }
        // Fetch data from the database.
        if let data = getDbData(id: id) {
            // Save to the cache.
            store[id] = data
            return data
        }

        return nil
    }
}
