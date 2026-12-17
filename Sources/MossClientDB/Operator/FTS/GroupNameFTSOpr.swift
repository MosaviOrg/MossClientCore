//
//  GroupNameFTSOpr.swift
//  MOSS
//

import Foundation
import MossKit
import WCDBSwift

public class GroupNameFTSOpr: BaseOperator {
    public static let shared = GroupNameFTSOpr()
    public let currentTableName = DatabaseVirtualTableName.groupNameFTS

    private var groupMetadataOpr: GroupMetadataOpr {
        return GroupMetadataOpr.shared
    }

    public func upsert(groupMetadataEntity: GroupMetadataEntity) throws {
        let id = groupMetadataEntity.id

        let object = GroupNameFTSEntity(
            id: id,
            name: groupMetadataEntity.name,
            remark: groupMetadataEntity.remark
        )

        try database.run(transaction: { [weak self] _ in
            guard let self else { return }
            if let oldData = self.find(id: id) {
                if oldData.name == object.name && oldData.remark == object.remark {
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

    /// Searches group names.
    public func search(keyword: String) throws -> [GroupMetadataEntity] {
        let tableColumn = Column(named: currentTableName)
        let expr1 = tableColumn.match("\(keyword)*")
        /* 1. Must be found in the FTS table */
        let objects: [GroupNameFTSEntity] = try database.getObjects(fromTable: currentTableName, where: expr1)

        let ids = objects.compactMap { $0.id }
        if ids.isEmpty {
            return []
        }
        /* 2. A record exists in the chat table */
        let existingFromChat = ChatOpr.shared.existingIds(ids: ids)
        /* 3. Query metadata from groupMetadataOpr */
        let result = groupMetadataOpr.find(ids: existingFromChat)
        return result
    }

    public func delete(id: String) throws {
        try database.delete(fromTable: currentTableName, where: GroupNameFTSEntity.Properties.id == id)
    }

    private func find(id: String) -> GroupNameFTSEntity? {
        let data: GroupNameFTSEntity? = try? database.getObject(fromTable: currentTableName, where: GroupNameFTSEntity.Properties.id == id)
        return data
    }
    private func insert(data: GroupNameFTSEntity) throws {
        try database.insert(data, intoTable: currentTableName)
    }
    private func update(data object: GroupNameFTSEntity) throws {
        try database.update(
            table: currentTableName,
            on: [
                GroupNameFTSEntity.Properties.name,
                GroupNameFTSEntity.Properties.remark
            ],
            with: object,
            where: GroupNameFTSEntity.Properties.id == object.id
        )
    }
}
