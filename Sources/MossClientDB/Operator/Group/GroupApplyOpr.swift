//
//  GroupApplyOpr.swift
//  MOSS
//

import Foundation
import MossKit
import WCDBSwift

public class GroupApplyOpr: BaseOperator {
    public static let shared = GroupApplyOpr()
    public let currentTableName = DatabaseTableName.groupApply

    /// Adds group applicants.
    public func insert(
        id: String,
        pubkey: String,
        createdAt: Int64
    ) throws {
        let entity = GroupApplyEntity(id: id, pubkey: pubkey, createdAt: createdAt)

        try database.insertOrReplace(entity, intoTable: currentTableName)
        NotificationCenter.default.post(name: .GroupMetadataEntityDidUpserted, object: id)
    }

    /// Returns the number of group applications.
    /// - Parameters:
    ///   - lastReadApplyAt: Time group applications were last viewed, used to check whether the chat list has new applications.
    public func countApplies(for groupId: String, lastReadApplyAt: Int64? = nil) -> Int? {
        // Filter out applications from users who are already group members
        let mb = DatabaseTableName.groupMember
        let expr2 = GroupMemberEntity.Properties.id.in(table: mb) == groupId
        let expr3 = GroupMemberEntity.Properties.pubkey.in(table: mb) == GroupApplyEntity.Properties.pubkey.in(table: currentTableName)
        let subQuery = StatementSelect().select(1).from(mb).where(expr2 && expr3)
        let notExistsExpr = Expression.notExists(subQuery)

        var expr1 = GroupApplyEntity.Properties.id == groupId
        if let lastReadApplyAt = lastReadApplyAt {
            expr1 = expr1 && GroupApplyEntity.Properties.createdAt > lastReadApplyAt
        }
        expr1 = expr1 && notExistsExpr

        let count: Int? = try? database.getRows(
            on: GroupApplyEntity.Properties.id,
            fromTable: currentTableName,
            where: expr1
        ).count
        return count
    }

    /// Returns the list of group applicants.
    public func findList(id: String) -> [GroupApplyEntity] {
        // Filter out applications from users who are already group members
        let mb = DatabaseTableName.groupMember
        let expr2 = GroupMemberEntity.Properties.id.in(table: mb) == id
        let expr3 = GroupMemberEntity.Properties.pubkey.in(table: mb) == GroupApplyEntity.Properties.pubkey.in(table: currentTableName)
        let subQuery = StatementSelect().select(1).from(mb).where(expr2 && expr3)
        let notExistsExpr = Expression.notExists(subQuery)

        let expr1 = GroupApplyEntity.Properties.id == id

        let data: [GroupApplyEntity]? = try? database.getObjects(
            fromTable: currentTableName,
            where: expr1 && notExistsExpr,
            orderBy: [GroupApplyEntity.Properties.createdAt.order(.descending)]
        )
        return data ?? []
    }

    /// Returns the application time of the last applicant in the group.
    /// - Returns: The application time, or 0 if the group has no applicants.
    public func findLastApplyTime(id: String) -> Int64 {
        let expr1 = GroupApplyEntity.Properties.id == id

        let data: GroupApplyEntity? = try? database.getObject(
            on: GroupApplyEntity.Properties.all,
            fromTable: currentTableName,
            where: expr1,
            orderBy: [GroupApplyEntity.Properties.createdAt.order(.descending)]
        )
        return data?.createdAt ?? 0
    }

    /// Deletes all applicants of the group.
    public func delete(id: String) throws {
        let expr1 = GroupApplyEntity.Properties.id == id

        try database.delete(fromTable: currentTableName, where: expr1)
    }
}
