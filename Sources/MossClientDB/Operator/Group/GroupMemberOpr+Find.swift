//
//  GroupMemberOpr+Find.swift
//  MOSS
//

import MossNostrKit
import MossKit
import WCDBSwift

extension GroupMemberOpr {

    /// Finds the current user's info in this group.
    public func findSelf(groupId id: String) -> GroupMemberEntity? {
        return find(groupId: id, pubkey: myPubkey)
    }

    /// Finds a specific member currently in the group.
    public func find(groupId id: String, pubkey: String) -> GroupMemberEntity? {
        let expr = GroupMemberEntity.Properties.id == id && GroupMemberEntity.Properties.pubkey == pubkey
        return try? database.getObject(
            fromTable: currentTableName,
            where: expr
        )
    }

    /// Returns the number of members currently in the group.
    public func countMembers(for groupId: String) -> Int? {
        let count: Int? = try? database.getRows(
            on: GroupMemberEntity.Properties.id,
            fromTable: currentTableName,
            where: GroupMemberEntity.Properties.id == groupId
        ).count
        return count
    }

    /// Finds all members currently in the group.
    /// - Parameters:
    ///   - id: Group ID.
    ///   - includeSelf: Whether to include the current user. Defaults to true.
    /// - Returns: List of group members, sorted by role descending and creation time ascending.
    public func find(id: String, includeSelf: Bool = true) -> [GroupMemberEntity] {
        let expr = GroupMemberEntity.Properties.id == id

        var whereCondition = expr
        if !includeSelf {
            whereCondition = whereCondition && GroupMemberEntity.Properties.pubkey != myPubkey
        }

        let data: [GroupMemberEntity]? = try? database.getObjects(
            fromTable: currentTableName,
            where: whereCondition,
            orderBy: [GroupMemberEntity.Properties.orderIndex.order(.ascending)]
        )

        /* Group owner comes first */
        var ownerEntity: GroupMemberEntity?
        let otherEntities =
            data?.filter { entity in
                if entity.role == .owner {
                    ownerEntity = entity
                    return false
                } else {
                    return true
                }
            } ?? []
        if let ownerEntity {
            return [ownerEntity] + otherEntities
        } else {
            return otherEntities
        }
    }

    /// Returns all regular members currently in the group.
    public func findMembers(id: String) -> [GroupMemberEntity] {
        let expr1 = GroupMemberEntity.Properties.id == id
        let expr2 = GroupMemberEntity.Properties._role == GroupMemberRole.member.rawValue
        let data: [GroupMemberEntity]? = try? database.getObjects(
            fromTable: currentTableName,
            where: expr1 && expr2,
            orderBy: [GroupMemberEntity.Properties.orderIndex.order(.ascending)]
        )
        return data ?? []
    }

    /// Returns the list of admins currently in the group.
    public func findAdmins(id: String) -> [GroupMemberEntity] {
        let expr = GroupMemberEntity.Properties.id == id
        //        let expr1 = GroupMemberEntity.Properties._role == GroupMemberRole.owner.rawValue
        let expr2 = GroupMemberEntity.Properties._role == GroupMemberRole.admin.rawValue
        let data: [GroupMemberEntity]? = try? database.getObjects(
            fromTable: currentTableName,
            where: expr && expr2,
            orderBy: [GroupMemberEntity.Properties.orderIndex.order(.ascending)]
        )
        return data ?? []
    }

    /// Returns whether a user is the group owner.
    public func isOwner(groupId id: String, pubkey: String) -> Bool {
        let expr = GroupMemberEntity.Properties.id == id
        let expr1 = GroupMemberEntity.Properties.pubkey == pubkey
        let expr2 = GroupMemberEntity.Properties._role == GroupMemberRole.owner.rawValue
        let data: GroupMemberEntity? = try? database.getObject(
            fromTable: currentTableName,
            where: expr && expr1 && expr2
        )
        return data != nil
    }

    /// Returns whether a user is an admin.
    public func isAdmin(groupId id: String, pubkey: String) -> Bool {
        let expr = GroupMemberEntity.Properties.id == id
        let expr1 = GroupMemberEntity.Properties.pubkey == pubkey
        let expr2 = GroupMemberEntity.Properties._role == GroupMemberRole.admin.rawValue
        let data: GroupMemberEntity? = try? database.getObject(
            fromTable: currentTableName,
            where: expr && expr1 && expr2
        )
        return data != nil
    }

    /// Finds all groups a user has currently joined.
    public func find(pubkey: String) -> [GroupMemberEntity] {
        let expr = GroupMemberEntity.Properties.pubkey == pubkey
        let data: [GroupMemberEntity]? = try? database.getObjects(
            fromTable: currentTableName,
            where: expr
        )
        return data ?? []
    }

    /// Finds a user's name in combination with group info.
    /// User alias > group alias > name > displayName > pubkey.
    public func findGroupUserName(groupId: String, pubkey: String) -> String {
        let m = DatabaseTableName.userMetadata
        let gm = DatabaseTableName.groupMember
        let selected: [ResultColumnConvertible] = [
            UserMetadataEntity.Properties.alias.in(table: m),
            GroupMemberEntity.Properties.alias.in(table: gm),
            UserMetadataEntity.Properties.name.in(table: m),
            UserMetadataEntity.Properties.displayName.in(table: m)
        ]
        // Query starting from the group member table so the group nickname isn't lost when the userMetadata row is missing.
        let subquery = GroupMemberEntity.Properties.pubkey.in(table: gm) == UserMetadataEntity.Properties.pubkey.in(table: m)
        let joinClause = Join(with: gm).leftJoin(m).on(subquery)
        let statementSelect = StatementSelect().select(selected).from(joinClause).where(
            GroupMemberEntity.Properties.id.in(table: gm) == groupId &&
                GroupMemberEntity.Properties.pubkey.in(table: gm) == pubkey
        )
        let row = try? database.getRow(from: statementSelect)
        guard let row else {
            return UserMetadataOpr.shared.findAliasUserName(pubkey: pubkey)
        }
        let userAlias = row[0].stringValue
        let groupAlias = row[1].stringValue
        let name = row[2].stringValue
        let displayName = row[3].stringValue
        if userAlias.count > 0 {
            return userAlias
        } else if groupAlias.count > 0 {
            return groupAlias
        } else if name.count > 0 {
            return name
        } else if displayName.count > 0 {
            return displayName
        } else {
            return NostrUtils.shortenPubkey(pubkey)
        }
    }

    /// Queries the group member version; returns 0 if the group doesn't exist.
    /// Returns the smallest memberVer in the current group.
    public func findVer(id: String) -> Int {
        let statementSelect = StatementSelect().select(
            GroupMemberEntity.Properties.memberVer.min()
        )
        statementSelect.from(currentTableName)
        statementSelect.where(GroupMemberEntity.Properties.id == id)
        let row = try? database.getRow(from: statementSelect)
        let memberVer = row?[0].intValue ?? 0
        return memberVer
    }

    /// Queries member versions of multiple groups.
    /// - Returns: `[groupId: memberVer]`。
    public func findVer() -> [String: Int] {
        var result: [String: Int] = [:]
        let statementSelect = StatementSelect().select(
            GroupMemberEntity.Properties.id,
            GroupMemberEntity.Properties.memberVer.min()
        )
        statementSelect.from(currentTableName).group(by: GroupMemberEntity.Properties.id)
        let rows = try? database.getRows(from: statementSelect)
        rows?.forEach { row in
            let groupId = row[0].stringValue
            let memberVer = row[1].intValue
            result[groupId] = memberVer
        }
        return result
    }

    /// Returns whether the group member exists.
    public func exist(id: String, pubkey: String) -> Bool {
        let statementSelect = StatementSelect().select(GroupMemberEntity.Properties.pubkey)
        statementSelect.from(currentTableName)
        statementSelect.where(GroupMemberEntity.Properties.id == id && GroupMemberEntity.Properties.pubkey == pubkey)
        let data = try? database.getValue(from: statementSelect)

        return data != nil
    }
}
