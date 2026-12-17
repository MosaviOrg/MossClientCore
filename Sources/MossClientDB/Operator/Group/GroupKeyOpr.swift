//
//  GroupKeyOpr.swift
//  MOSS
//

import Foundation
import MossKit
import WCDBSwift

public class GroupKeyOpr: BaseOperator {
    public static let shared = GroupKeyOpr()
    public let currentTableName = DatabaseTableName.groupKey

    public func insert(_ entity: GroupKeyEntity) throws {
        try database.insertOrReplace(entity, intoTable: currentTableName)
    }

    public func insert(_ entities: [GroupKeyEntity]) throws {
        try database.insertOrReplace(entities, intoTable: currentTableName)
    }

    /// Adds a group key.
    public func insert(
        id: String,
        pubkey: String,
        privkey: String,
        type: GroupKeyType? = nil,
        createdAt: Int64
    ) throws {
        let entity = GroupKeyEntity(id: id, pubkey: pubkey, privkey: privkey)

        try database.insertOrIgnore(entity, intoTable: currentTableName)
    }

    /// Queries group keys.
    public func find(pubkey: String) -> GroupKeyEntity? {
        let data: GroupKeyEntity? = try? database.getObject(
            fromTable: currentTableName,
            where: GroupKeyEntity.Properties.pubkey == pubkey
        )

        return data
    }
    public func find(pubkeys: [String]) -> [GroupKeyEntity] {
        let expr1 = GroupKeyEntity.Properties.pubkey.in(pubkeys)
        let data: [GroupKeyEntity]? = try? database.getObjects(
            fromTable: currentTableName,
            where: expr1,
            orderBy: [GroupKeyEntity.Properties.ver.order(.descending)]
        )
        return data ?? []
    }

    /// Queries the genkey with the largest ver in each group.
    /// Returns: `[groupId: genPubkey]`.
    public func findNewestGenkeyPerGroup() -> [String: String] {
        let statementSelect = StatementSelect().select(
            GroupKeyEntity.Properties.id,
            GroupKeyEntity.Properties.pubkey,
            GroupKeyEntity.Properties.ver.max()
        )
        statementSelect.from(currentTableName).group(by: GroupKeyEntity.Properties.id)
        let rows = try? database.getRows(from: statementSelect)
        guard let rows else {
            return [:]
        }

        // [groupId: genPubkey]
        var genPubkeys: [String: String] = [:]
        rows.forEach { row in
            let groupId = row[0].stringValue
            let pubkey = row[1].stringValue

            genPubkeys[groupId] = pubkey
        }

        return genPubkeys
    }

    /// Queries the latest genkey pubkey of each group, used only for subscriptions.
    /// If I'm not a member of a group, that group's genkey is not returned.
    public func findGenPubkeys() -> [String] {
        // Query groups I'm a member of
        var groupIdSet: Set<String> = []
        let memberEntities = GroupMemberOpr.shared.find(pubkey: myPubkey)
        for member in memberEntities {
            groupIdSet.insert(member.id)
        }
        if groupIdSet.isEmpty {
            return []
        }

        let allMaxVerGenkeys = findNewestGenkeyPerGroup()
        var genPubkeys: [String] = []
        for groupId in groupIdSet {
            // Only add genkey pubkeys of groups I'm a member of
            if let genPubkey = allMaxVerGenkeys[groupId] {
                genPubkeys.append(genPubkey)
            }
        }
        return genPubkeys
    }

    /// Queries the latest genkey of each group.
    public func findAllNewestGenkeys() -> [GroupKeyEntity] {
        let allMaxVerGenkeys = findNewestGenkeyPerGroup()
        let data = find(pubkeys: Array(allMaxVerGenkeys.values))

        return data
    }

    /// Queries the group's latest member genkey.
    public func findGenkey(id: String) -> GroupKeyEntity? {
        let expr1 = GroupKeyEntity.Properties.id == id

        let data: GroupKeyEntity? = try? database.getObject(
            fromTable: currentTableName,
            where: expr1,
            orderBy: [GroupKeyEntity.Properties.ver.order(.descending)]
        )
        return data
    }

    /// Queries all genkeys of the group.
    public func findGenkeys(id: String) -> [GroupKeyEntity] {
        let expr1 = GroupKeyEntity.Properties.id == id

        let data: [GroupKeyEntity]? = try? database.getObjects(
            fromTable: currentTableName,
            where: expr1,
            orderBy: [GroupKeyEntity.Properties.ver.order(.descending)]
        )
        return data ?? []
    }

    /// Queries all keys whose insertedAt is greater than or equal to the specified time.
    public func findKeyList(since insertedAt: Int) -> [GroupKeyEntity] {
        let expr1 = GroupKeyEntity.Properties.insertedAt >= insertedAt
        let data: [GroupKeyEntity]? = try? database.getObjects(
            fromTable: currentTableName,
            where: expr1
        )
        return data ?? []
    }

    /// Queries records in the specified groupId with createdAt >= timestamp, plus the latest 5 with createdAt < timestamp.
    public func findAroundInsertedAt(id: String, insertedAt: Int) -> [GroupKeyEntity] {
        // 1. Condition: id = groupId AND createdAt >= timestamp.
        let newerList: [GroupKeyEntity]? = try? database.getObjects(
            fromTable: currentTableName,
            where: GroupKeyEntity.Properties.id == id && GroupKeyEntity.Properties.insertedAt >= insertedAt
        )

        // 2. Condition: id = groupId AND createdAt < timestamp, take the 5 records with the largest ver.
        let olderList: [GroupKeyEntity]? = try? database.getObjects(
            fromTable: currentTableName,
            where: GroupKeyEntity.Properties.id == id && GroupKeyEntity.Properties.insertedAt < insertedAt,
            orderBy: [GroupKeyEntity.Properties.ver.order(.descending), GroupKeyEntity.Properties.insertedAt.order(.descending)],
            limit: 5
        )

        var result = newerList ?? []
        if let olderList {
            result.append(contentsOf: olderList)
        }
        return result
    }

    /// Queries the group key version.
    public func findVer(id: String) -> Int {
        let statementSelect = StatementSelect().select(GroupKeyEntity.Properties.ver)
        statementSelect.from(currentTableName)
        statementSelect.where(GroupKeyEntity.Properties.id == id)
        statementSelect.order(by: [GroupKeyEntity.Properties.ver.order(.descending)])
        let data = try? database.getValue(from: statementSelect)

        return data?.intValue ?? 0
    }

    // MARK: - Private Methods

    ///  Used by find group key; returns the max-ver condition.
    private func maxVerCondition(name: String) -> Condition {
        let maxVerName = "maxVerName"  // DatabaseTableName.groupKey
        let maxVerTableName = "\(DatabaseTableName.groupKey) \(maxVerName)"

        let maxVerSelect = StatementSelect().select([GroupKeyEntity.Properties.ver.in(table: maxVerName).max()])
        maxVerSelect.from(maxVerTableName)
        maxVerSelect.where(GroupKeyEntity.Properties.id.in(table: name) == GroupKeyEntity.Properties.id.in(table: maxVerName))
        return maxVerSelect
    }

    /// Used to find group keys; returns the query condition for the largest public key.
    private func maxPubkeyCondition(name: String) -> Condition {
        let maxPubkeyName = "maxPubkeyName"  // DatabaseTableName.groupKey
        let maxPubkeyTableName = "\(DatabaseTableName.groupKey) \(maxPubkeyName)"

        let maxPubkeySelect = StatementSelect().select([GroupKeyEntity.Properties.pubkey.in(table: maxPubkeyName).max()])
        maxPubkeySelect.from(maxPubkeyTableName)
        maxPubkeySelect.where(
            GroupKeyEntity.Properties.id.in(table: name) == GroupKeyEntity.Properties.id.in(table: maxPubkeyName)
                && GroupKeyEntity.Properties.ver.in(table: maxPubkeyName) == GroupKeyEntity.Properties.ver.in(table: name)
        )
        return maxPubkeySelect
    }
}
