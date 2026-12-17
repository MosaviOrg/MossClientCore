//
//  MomentsInteractionOpr.swift
//  MOSS
//

import Foundation
import MossKit
import WCDBSwift

public class MomentsInteractionOpr: BaseOperator {
    public static let shared = MomentsInteractionOpr()

    public let currentTableName = DatabaseTableName.momentsInteraction

    public func upsert(_ data: [(entity: MomentsInteractionEntity, isDeleted: Bool)]) throws {
        guard !data.isEmpty else { return }
        try database.run(transaction: { [weak self] _ in
            guard let self else { return }
            let ids = data.map { $0.entity.id }

            let existingEntities = find(ids: ids)
            // If it is deleted and not in existingEntities, skip it.
            let entities = data.filter { item in
                if item.isDeleted {
                    return existingEntities.contains(where: { $0.id == item.entity.id })
                }
                return true
            }.map { $0.entity }

            for oldItem in existingEntities {
                if let target = entities.first(where: { $0.id == oldItem.id }) {
                    // Keep the existing insertAt.
                    target.insertedAt = oldItem.insertedAt
                }
            }
            try database.insertOrReplace(entities, intoTable: currentTableName)
        })
    }

    public func find(ids: [String]) -> [MomentsInteractionEntity] {
        let condition = MomentsInteractionEntity.Properties.id.in(ids)
        let data: [MomentsInteractionEntity]? = try? database.getObjects(fromTable: currentTableName, where: condition)
        return data ?? []
    }

    /// Returns the interaction message list, sorted by insertedAt descending.
    /// - Parameters:
    ///   - until: 13-digit timestamp; returns data with timestamps less than until.
    ///   - lastReadedAt: 13-digit timestamp of the last read; returns data newer than lastReadedAt.
    ///   - limit: Maximum number of results.
    public func list(
        until: Int64? = nil,
        lastReadAt: Int64? = nil,
        limit: Int = 20
    ) -> [MomentsInteractionEntity] {
        var expr: Condition?
        if let until {
            expr = MomentsInteractionEntity.Properties.insertedAt < until
        }
        if let lastReadAt {
            let insertAtExpr = MomentsInteractionEntity.Properties.insertedAt > lastReadAt
            if let condition = expr?.asExpression() {
                expr = condition && insertAtExpr
            } else {
                expr = insertAtExpr
            }
        }

        let data: [MomentsInteractionEntity]? = try? database.getObjects(
            fromTable: currentTableName,
            where: expr,
            orderBy: [MomentsInteractionEntity.Properties.insertedAt.order(.descending)],
            limit: limit
        )
        return data ?? []
    }

    public func exist(id: String) -> Bool {
        let condition = MomentsInteractionEntity.Properties.id == id
        let data: MomentsInteractionEntity? = try? database.getObject(fromTable: currentTableName, where: condition)

        return data != nil
    }

    /// Computes the unread count and the latest unread item.
    public func countUnread(lastReadAt: Int64) -> (count: Int, lastEntity: MomentsInteractionEntity?) {
        let expr = MomentsInteractionEntity.Properties.insertedAt > lastReadAt

        let statementSelect = StatementSelect().select(MomentsInteractionEntity.Properties.id)
        statementSelect.from(currentTableName)
        statementSelect.where(expr)

        let data = try? database.getRows(from: statementSelect)
        let count = data?.count ?? 0

        if count == 0 {
            return (0, nil)
        }

        let lastEntity: MomentsInteractionEntity? = try? database.getObject(
            fromTable: currentTableName,
            orderBy: [MomentsInteractionEntity.Properties.insertedAt.order(.descending)]
        )

        return (count, lastEntity)
    }
}
