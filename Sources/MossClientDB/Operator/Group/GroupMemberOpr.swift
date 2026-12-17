//
//  GroupMemberOpr.swift
//  MOSS
//

import Foundation
import MossKit
import MossNostrKit
import WCDBSwift

/// Group member operations.
public class GroupMemberOpr: BaseOperator {
    public static let MemberUpdateKey = "member_update_list"

    public static let shared = GroupMemberOpr()
    public let currentTableName = DatabaseTableName.groupMember

    public var groupMemberFTSOpr: GroupMemberFTSOpr {
        return GroupMemberFTSOpr.shared
    }

    // MARK: - Operations

    /// Adds a list of members.
    public func insert(with entities: [GroupMemberEntity], isNotify: Bool = true) throws {
        try database.run(transaction: { [self] _ in
            try database.insertOrReplace(entities, intoTable: currentTableName)
            // Update the FTS table with the member's group nickname
            for entity in entities {
                if let alias = entity.alias {
                    try? groupMemberFTSOpr.upsert(groupId: entity.id, pubkey: entity.pubkey, alias: alias)
                }
            }
        })
        if let groupId = entities.first?.id, isNotify {
            let userInfo = [GroupMemberOpr.MemberUpdateKey: entities.map { $0.pubkey }]
            NotificationCenter.default.post(name: .GroupMemberDidUpserted, object: groupId, userInfo: userInfo)
        }
    }

    /// Updates user info; inserts a new record if the member doesn't exist.
    public func upsert(_ data: GroupMemberDTO, isNotify: Bool = true) throws {
        let existing = exist(id: data.groupId, pubkey: data.pubkey)
        if existing {
            let expr = GroupMemberEntity.Properties.id == data.groupId && GroupMemberEntity.Properties.pubkey == data.pubkey
            try database.update(
                table: currentTableName,
                on: [GroupMemberEntity.Properties.alias, GroupMemberEntity.Properties.orderIndex, GroupMemberEntity.Properties.memberVer],
                with: [data.alias, data.orderIndex, data.memberVer],
                where: expr
            )
        } else {
            let entity = GroupMemberEntity(
                id: data.groupId,
                pubkey: data.pubkey,
                alias: data.alias,
                orderIndex: data.orderIndex,
                memberVer: data.memberVer
            )
            try database.insertOrIgnore(
                entity,
                on: [
                    GroupMemberEntity.Properties.id,
                    GroupMemberEntity.Properties.pubkey,
                    GroupMemberEntity.Properties.alias,
                    GroupMemberEntity.Properties.orderIndex,
                    GroupMemberEntity.Properties.memberVer
                ],
                intoTable: GroupMemberOpr.shared.currentTableName
            )
        }
        // Update the FTS table with the member's group nickname
        if let alias = data.alias {
            try? groupMemberFTSOpr.upsert(groupId: data.groupId, pubkey: data.pubkey, alias: alias)
        }

        if isNotify {
            let userInfo = [GroupMemberOpr.MemberUpdateKey: [data.pubkey]]
            NotificationCenter.default.post(name: .GroupMemberDidUpserted, object: data.groupId, userInfo: userInfo)
        }
    }

    /// Sets the specified members as admins.
    public func addAdmin(
        groupId id: String,
        pubkeyList: [String],
        isNotify: Bool = true
    ) throws {
        if pubkeyList.isEmpty { return }
        let expr = GroupMemberEntity.Properties.id == id && GroupMemberEntity.Properties.pubkey.in(pubkeyList)
        try database.update(
            table: currentTableName,
            on: [GroupMemberEntity.Properties._role],
            with: [GroupMemberRole.admin.rawValue],
            where: expr
        )
        if isNotify {
            let userInfo = [GroupMemberOpr.MemberUpdateKey: pubkeyList]
            NotificationCenter.default.post(name: .GroupMemberDidUpserted, object: id, userInfo: userInfo)
        }
    }

    /// Removes admin role from the specified members.
    public func removeAdmin(
        groupId id: String,
        pubkeyList: [String],
        isNotify: Bool = true
    ) throws {
        if pubkeyList.isEmpty { return }
        let expr = GroupMemberEntity.Properties.id == id && GroupMemberEntity.Properties.pubkey.in(pubkeyList)
        try database.update(
            table: currentTableName,
            on: [GroupMemberEntity.Properties._role],
            with: [GroupMemberRole.member.rawValue],
            where: expr
        )
        if isNotify {
            let userInfo = [GroupMemberOpr.MemberUpdateKey: pubkeyList]
            NotificationCenter.default.post(name: .GroupMemberDidUpserted, object: id, userInfo: userInfo)
        }
    }

    /// Resets the owner and admin list, updating owner and admin roles to the latest state.
    /// - Parameters:
    ///   - owner: Owner public key (optional). If not provided, the owner is not updated.
    ///   - adminList: List of admin public keys.
    public func resetAllRoles(
        groupId id: String,
        owner: String? = nil,
        adminList: [String]? = nil,
        isNotify: Bool = true
    ) throws {
        var notifyList: [String] = []
        if let adminList {
            notifyList = adminList
            // Remove all admin roles and reassign admins based on adminList
            try resetAllAdmin(groupId: id, adminList: adminList)
        }
        // Reset the owner role
        if let owner {
            notifyList.append(owner)
            try resetOwner(groupId: id, owner: owner)
        }
        if isNotify {
            let userInfo = [GroupMemberOpr.MemberUpdateKey: notifyList]
            NotificationCenter.default.post(name: .GroupMemberDidUpserted, object: id, userInfo: userInfo)
        }
    }

    /// Updates memberVer of all members to the specified value.
    public func updateAllMemberVer(groupId: String, memberVer: Int) throws {
        let expr = GroupMemberEntity.Properties.id == groupId
        try database.update(
            table: currentTableName,
            on: [GroupMemberEntity.Properties.memberVer],
            with: [memberVer],
            where: expr
        )
    }

    /// Deletes a group member.
    public func delete(id: String, pubkey: String, isNotify: Bool = true) throws {
        try delete(id: id, pubkeyList: [pubkey], isNotify: isNotify)
    }

    /// Deletes a list of group members.
    public func delete(id: String, pubkeyList: [String], isNotify: Bool = true) throws {
        if pubkeyList.isEmpty { return }

        try database.delete(
            fromTable: currentTableName,
            where: GroupMemberEntity.Properties.id == id && GroupMemberEntity.Properties.pubkey.in(pubkeyList)
        )
        // Update the FTS table
        try? groupMemberFTSOpr.delete(groupId: id, pubkeys: pubkeyList)
        if isNotify {
            NotificationCenter.default.post(name: .GroupMemberDidUpserted, object: id)
        }
    }

    /// Deletes all members of the specified group.
    public func deleteAll(id: String, isNotify: Bool = true) throws {
        try database.delete(
            fromTable: currentTableName,
            where: GroupMemberEntity.Properties.id == id
        )
        // Update the FTS table
        try? groupMemberFTSOpr.deleteAll(groupId: id)
        if isNotify {
            NotificationCenter.default.post(name: .GroupMemberDidUpserted, object: id)
        }
    }

    /// Resets the admin list (owner and admin roles must be updated together).
    /// 1. Remove all admin roles.
    /// 2. Set the specified members as admins.
    private func resetAllAdmin(
        groupId id: String,
        adminList: [String]
    ) throws {
        // Remove all admin roles
        let removeExpr = GroupMemberEntity.Properties.id == id && GroupMemberEntity.Properties._role == GroupMemberRole.admin.rawValue
        try database.update(
            table: currentTableName,
            on: [GroupMemberEntity.Properties._role],
            with: [GroupMemberRole.member.rawValue],
            where: removeExpr
        )

        if adminList.isEmpty { return }
        // Set new admin roles
        let adminExpr = GroupMemberEntity.Properties.id == id && GroupMemberEntity.Properties.pubkey.in(adminList)
        try database.update(
            table: currentTableName,
            on: [GroupMemberEntity.Properties._role],
            with: [GroupMemberRole.admin.rawValue],
            where: adminExpr
        )
    }

    /// Resets the owner role: sets the specified member as owner and removes the previous owner's role.
    private func resetOwner(
        groupId id: String,
        owner: String
    ) throws {
        // First remove the owner role from other members.
        let resetExpr = GroupMemberEntity.Properties.id == id && GroupMemberEntity.Properties._role == GroupMemberRole.owner.rawValue
        try database.update(
            table: currentTableName,
            on: [GroupMemberEntity.Properties._role],
            with: [GroupMemberRole.member.rawValue],
            where: resetExpr
        )
        // Set the owner role for the new owner.
        let ownerExpr = GroupMemberEntity.Properties.id == id && GroupMemberEntity.Properties.pubkey == owner
        try database.update(
            table: currentTableName,
            on: [GroupMemberEntity.Properties._role],
            with: [GroupMemberRole.owner.rawValue],
            where: ownerExpr
        )
    }
}
