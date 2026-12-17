//
//  ChannelMemberOpr.swift
//  MOSS
//

import Foundation
import MossKit
import WCDBSwift

/// Channel member operations.
public class ChannelMemberOpr: BaseOperator {
    public static let MemberUpdateKey = "channel_member_update_list"

    public static let shared = ChannelMemberOpr()
    public let currentTableName = DatabaseTableName.channelMember

    // MARK: - Insert and Update

    /// Adds a list of members.
    public func insert(with entities: [ChannelMemberEntity], isNotify: Bool = true) throws {
        try database.insertOrReplace(entities, intoTable: currentTableName)

        if let channelId = entities.first?.id, isNotify {
            postMemberDidUpserted(
                channelId: channelId,
                pubkeys: entities.map { $0.pubkey }
            )
        }
    }

    /// Updates user info; inserts a new record if the member doesn't exist.
    public func upsert(_ data: ChannelMemberDTO, isNotify: Bool = true) throws {
        let existing = exist(id: data.channelId, pubkey: data.pubkey)
        if existing {
            let expr = ChannelMemberEntity.Properties.id == data.channelId && ChannelMemberEntity.Properties.pubkey == data.pubkey
            if let isHidden = data.isHidden {
                try database.update(
                    table: currentTableName,
                    on: [ChannelMemberEntity.Properties.alias, ChannelMemberEntity.Properties.isHidden],
                    with: [data.alias, isHidden],
                    where: expr
                )
            } else {
                try database.update(
                    table: currentTableName,
                    on: [ChannelMemberEntity.Properties.alias],
                    with: [data.alias],
                    where: expr
                )
            }
        } else {
            let entity = ChannelMemberEntity(
                id: data.channelId,
                pubkey: data.pubkey,
                alias: data.alias,
                isHidden: data.isHidden ?? false
            )
            try database.insertOrIgnore(
                entity,
                on: [
                    ChannelMemberEntity.Properties.id,
                    ChannelMemberEntity.Properties.pubkey,
                    ChannelMemberEntity.Properties.alias,
                    ChannelMemberEntity.Properties.isHidden
                ],
                intoTable: currentTableName
            )
        }

        if isNotify {
            postMemberDidUpserted(
                channelId: data.channelId,
                pubkeys: [data.pubkey]
            )
        }
    }

    // MARK: - Owner and Admin Snapshot

    /// Replaces the owner/admin snapshot of the specified channel.
    /// - Note: This function only replaces the locally cached owner/admin and does not handle regular members.
    public func replaceOwnerAdminSnapshot(
        channelId id: String,
        entities: [ChannelMemberEntity],
        isNotify: Bool = true
    ) throws {
        let snapshotEntities = entities.filter {
            $0.id == id && ($0.role == .owner || $0.role == .admin)
        }
        guard !snapshotEntities.isEmpty else {
            return
        }

        var notifyPubkeys: [String] = snapshotEntities.map { $0.pubkey }
        let roleExpr = ChannelMemberEntity.Properties.id == id &&
            (ChannelMemberEntity.Properties._role == ChannelMemberRole.owner.rawValue ||
                ChannelMemberEntity.Properties._role == ChannelMemberRole.admin.rawValue)

        try database.run(transaction: { [self] _ in
            let oldRoleEntities: [ChannelMemberEntity] = try database.getObjects(
                fromTable: currentTableName,
                where: roleExpr
            )
            notifyPubkeys.append(contentsOf: oldRoleEntities.map { $0.pubkey })

            try database.delete(
                fromTable: currentTableName,
                where: roleExpr
            )
            try database.insertOrReplace(snapshotEntities, intoTable: currentTableName)
        })

        if isNotify {
            postMemberDidUpserted(
                channelId: id,
                pubkeys: Array(Set(notifyPubkeys))
            )
        }
    }

    // MARK: - Role Changes

    /// Sets the specified members as admins.
    public func addAdmin(
        channelId id: String,
        pubkeyList: [String],
        isNotify: Bool = true
    ) throws {
        if pubkeyList.isEmpty { return }
        let expr = ChannelMemberEntity.Properties.id == id && ChannelMemberEntity.Properties.pubkey.in(pubkeyList)
        try database.update(
            table: currentTableName,
            on: [ChannelMemberEntity.Properties._role],
            with: [ChannelMemberRole.admin.rawValue],
            where: expr
        )
        if isNotify {
            postMemberDidUpserted(channelId: id, pubkeys: pubkeyList)
        }
    }

    /// Removes admin role from the specified members.
    public func removeAdmin(
        channelId id: String,
        pubkeyList: [String],
        isNotify: Bool = true
    ) throws {
        if pubkeyList.isEmpty { return }
        let expr = ChannelMemberEntity.Properties.id == id && ChannelMemberEntity.Properties.pubkey.in(pubkeyList)
        try database.update(
            table: currentTableName,
            on: [ChannelMemberEntity.Properties._role],
            with: [ChannelMemberRole.member.rawValue],
            where: expr
        )
        if isNotify {
            postMemberDidUpserted(channelId: id, pubkeys: pubkeyList)
        }
    }

    // MARK: - Delete

    /// Deletes a channel member.
    public func delete(id: String, pubkey: String, isNotify: Bool = true) throws {
        try delete(id: id, pubkeyList: [pubkey], isNotify: isNotify)
    }

    /// Deletes a list of channel members.
    public func delete(id: String, pubkeyList: [String], isNotify: Bool = true) throws {
        if pubkeyList.isEmpty { return }

        try database.delete(
            fromTable: currentTableName,
            where: ChannelMemberEntity.Properties.id == id && ChannelMemberEntity.Properties.pubkey.in(pubkeyList)
        )

        if isNotify {
            postMemberDidUpserted(channelId: id)
        }
    }

    /// Deletes all members of the specified channel.
    public func deleteAll(id: String, isNotify: Bool = true) throws {
        try database.delete(
            fromTable: currentTableName,
            where: ChannelMemberEntity.Properties.id == id
        )

        if isNotify {
            postMemberDidUpserted(channelId: id)
        }
    }

    // MARK: - Private Methods

    private func postMemberDidUpserted(
        channelId: String,
        pubkeys: [String]? = nil
    ) {
        var userInfo: [AnyHashable: Any]?
        if let pubkeys {
            userInfo = [ChannelMemberOpr.MemberUpdateKey: pubkeys]
        }
        NotificationCenter.default.post(
            name: .ChannelMemberDidUpserted,
            object: channelId,
            userInfo: userInfo
        )
    }
}
