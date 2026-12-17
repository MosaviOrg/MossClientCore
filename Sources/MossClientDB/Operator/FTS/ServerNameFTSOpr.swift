//
//  ServerNameFTSOpr.swift
//  MOSS
//

import Foundation
import MossKit
import WCDBSwift

/// FTS operations for team account and service account names.
public class ServerNameFTSOpr: BaseOperator {
    public static let shared = ServerNameFTSOpr()
    public let currentTableName = DatabaseVirtualTableName.serverNameFTS

    private var serverMetadataOpr: ServerMetadataOpr {
        return ServerMetadataOpr.shared
    }

    public func upsert(serverMetadataEntity: ServerMetadataEntity) throws {
        let id = serverMetadataEntity.id
        let lang = serverMetadataEntity.lang

        let object = ServerNameFTSEntity(
            id: id,
            lang: lang,
            name: serverMetadataEntity.name
        )

        try database.run(transaction: { [weak self] _ in
            guard let self else { return }
            if let oldData = self.find(id: id, lang: lang) {
                if oldData.name == object.name {
                    return
                }
                // Update.
                try self.update(data: object)
            } else {
                // Insert.
                try self.insert(data: object)
            }
        })
    }

    /// Searches server names.
    public func search(keyword: String, lang: String) throws -> [ServerMetadataEntity] {
        let tableColumn = Column(named: currentTableName)
        let expr1 = tableColumn.match("\(keyword)*")
        let expr2 = ServerNameFTSEntity.Properties.lang == lang
        let expr = expr1 && expr2

        let objects: [ServerNameFTSEntity] = try database.getObjects(fromTable: currentTableName, where: expr)

        let ids = objects.compactMap { $0.id }
        if ids.isEmpty {
            return []
        }

        let result = serverMetadataOpr.find(ids: ids, lang: lang)
        return result
    }

    private func find(id: String, lang: String) -> ServerNameFTSEntity? {
        let condition = ServerNameFTSEntity.Properties.id == id && ServerNameFTSEntity.Properties.lang == lang
        let data: ServerNameFTSEntity? = try? database.getObject(fromTable: currentTableName, where: condition)
        return data
    }
    private func insert(data: ServerNameFTSEntity) throws {
        try database.insert(data, intoTable: currentTableName)
    }
    private func update(data: ServerNameFTSEntity) throws {
        let condition = ServerNameFTSEntity.Properties.id == data.id && ServerNameFTSEntity.Properties.lang == data.lang
        try database.update(
            table: currentTableName,
            on: [ServerNameFTSEntity.Properties.name],
            with: data,
            where: condition
        )
    }
}
