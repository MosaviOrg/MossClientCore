//
//  ChatMetadataOpr.swift
//  MOSS
//

import Foundation
import MossKit
import WCDBSwift

/// ChatMetadataOpr operates on the chat metadata table.
public class ChatMetadataOpr: BaseOperator {
    public static let shared = ChatMetadataOpr()
    public let currentTableName = DatabaseTableName.chatMetadata

    // MARK: - Find

    /// Queries by id.
    public func find(id: String) -> ChatMetadataEntity? {
        let data: ChatMetadataEntity? = try? database.getObject(
            fromTable: currentTableName,
            where: ChatMetadataEntity.CodingKeys.id == id
        )
        return data
    }

    /// Queries all chat metadata.
    public func list() -> [ChatMetadataEntity] {
        let data: [ChatMetadataEntity]? = try? database.getObjects(fromTable: currentTableName)
        return data ?? []
    }

    // MARK: - Update
    /// Updates only burn-after-reading related data.
    public func upsertForBARTTL(_ object: ChatMetadataEntity, isNotify: Bool = true) throws {
        try database.run(transaction: { [weak self] _ in
            guard let self else { return }
            let chatID = object.id
            if self.find(id: chatID) != nil {
                try database.update(
                    table: currentTableName,
                    on: [
                        ChatMetadataEntity.Properties.barEventId,
                        ChatMetadataEntity.Properties._barType,
                        ChatMetadataEntity.Properties.barTTL,
                        ChatMetadataEntity.Properties.barCreatedAt
                    ],
                    with: object,
                    where: ChatMetadataEntity.Properties.id == chatID
                )
            } else {
                // Insert.
                try self.insert(data: object)
            }
            if isNotify {
                NotificationCenter.default.post(name: .ChatMetadataDidUpserted, object: chatID)
            }
        })
    }

    private func insert(data: ChatMetadataEntity) throws {
        try database.insert(data, intoTable: currentTableName)
    }
}
