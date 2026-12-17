//
//  ServerMetadataOpr.swift
//  MOSS
//

import Foundation
import MossKit
import WCDBSwift

/// Service account metadata table operations.
public class ServerMetadataOpr: BaseOperator {
    public static let shared = ServerMetadataOpr()

    public let currentTableName = DatabaseTableName.serverMetadata

    public var serverNameFTSOpr: ServerNameFTSOpr {
        return ServerNameFTSOpr.shared
    }

    public func upsert(data: [ServerMetadataEntity]) throws {
        try database.insertOrReplace(data, intoTable: currentTableName)
        /// Update the FTS table.
        for item in data {
            try? serverNameFTSOpr.upsert(serverMetadataEntity: item)
        }
    }

    /// Finds service account metadata.
    public func find(id: String, lang: String? = nil) -> ServerMetadataEntity? {
        let lang = lang ?? "en"
        let idExpr = ServerMetadataEntity.Properties.id == id
        let condition = idExpr && ServerMetadataEntity.Properties.lang == lang
        if let object: ServerMetadataEntity = try? database.getObject(fromTable: currentTableName, where: condition) {
            return object
        }
        let enCondition = idExpr && ServerMetadataEntity.Properties.lang == "en"
        return try? database.getObject(fromTable: currentTableName, where: enCondition)
    }

    /// Finds service account metadata in batch.
    public func find(ids: [String], lang: String? = nil) -> [ServerMetadataEntity] {
        let lang = lang ?? "en"
        let expr1 = ServerMetadataEntity.Properties.id.in(ids)
        let condition = expr1 && ServerMetadataEntity.Properties.lang == lang
        let objects: [ServerMetadataEntity]? = try? database.getObjects(fromTable: currentTableName, where: condition)
        return objects ?? []
    }

    /// Finds the team account for the specified language and converts it to a contact; falls back to English if that language is unavailable.
    public func findTeamAsContact(lang: String? = nil) -> ContactEntity? {
        let condition = ServerMetadataEntity.Properties._type == ServerMetadataType.team.rawValue
        let team: ServerMetadataEntity? = try? database.getObject(fromTable: currentTableName, where: condition)

        guard let team else {
            return nil
        }
        let localizedTeam = find(id: team.id, lang: lang) ?? team

        let contact = ContactEntity(
            pubkey: team.id,
            type: .moss,
            // Generate the sort index from the server-provided name so the shared SDK does not hard-code the host app's brand name.
            nameLatin: localizedTeam.name.latinString()
        )
        return contact
    }

    /// Finds the team account.
    public func findTeam() -> ServerMetadataEntity? {
        let condition = ServerMetadataEntity.Properties._type == ServerMetadataType.team.rawValue
        return try? database.getObject(fromTable: currentTableName, where: condition)
    }
}
