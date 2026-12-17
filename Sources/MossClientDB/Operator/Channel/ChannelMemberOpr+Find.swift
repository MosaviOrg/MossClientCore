//
//  ChannelMemberOpr+Find.swift
//  MOSS
//

import MossNostrKit
import MossKit
import WCDBSwift

extension ChannelMemberOpr {

    /// Finds the current user's info in this channel.
    public func findSelf(channelId id: String) -> ChannelMemberEntity? {
        return find(channelId: id, pubkey: myPubkey)
    }

    /// Finds a specific member currently in the channel.
    public func find(channelId id: String, pubkey: String) -> ChannelMemberEntity? {
        let expr = ChannelMemberEntity.Properties.id == id && ChannelMemberEntity.Properties.pubkey == pubkey
        return try? database.getObject(
            fromTable: currentTableName,
            where: expr
        )
    }

    /// Returns the number of members currently in the channel.
    public func countMembers(for channelId: String) -> Int? {
        let count: Int? = try? database.getRows(
            on: ChannelMemberEntity.Properties.id,
            fromTable: currentTableName,
            where: ChannelMemberEntity.Properties.id == channelId
        ).count
        return count
    }

    /// Finds all members currently in the channel.
    /// - Parameters:
    ///   - id: Channel ID.
    ///   - includeSelf: Whether to include the current user. Defaults to true.
    /// - Returns: List of channel members.
    public func find(id: String, includeSelf: Bool = true) -> [ChannelMemberEntity] {
        let expr = ChannelMemberEntity.Properties.id == id

        var whereCondition = expr
        if !includeSelf {
            whereCondition = whereCondition && ChannelMemberEntity.Properties.pubkey != myPubkey
        }

        let data: [ChannelMemberEntity]? = try? database.getObjects(
            fromTable: currentTableName,
            where: whereCondition,
            orderBy: [rowidColumn.order(.ascending)]
        )

        /* Channel owner comes first */
        var ownerEntity: ChannelMemberEntity?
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

    /// Returns all regular members currently in the channel.
    public func findMembers(id: String) -> [ChannelMemberEntity] {
        let expr1 = ChannelMemberEntity.Properties.id == id
        let expr2 = ChannelMemberEntity.Properties._role == ChannelMemberRole.member.rawValue
        let data: [ChannelMemberEntity]? = try? database.getObjects(
            fromTable: currentTableName,
            where: expr1 && expr2,
            orderBy: [rowidColumn.order(.ascending)]
        )
        return data ?? []
    }

    /// Returns the list of admins currently in the channel.
    public func findAdmins(id: String) -> [ChannelMemberEntity] {
        let expr = ChannelMemberEntity.Properties.id == id
        let expr2 = ChannelMemberEntity.Properties._role == ChannelMemberRole.admin.rawValue
        let data: [ChannelMemberEntity]? = try? database.getObjects(
            fromTable: currentTableName,
            where: expr && expr2,
            orderBy: [rowidColumn.order(.ascending)]
        )
        return data ?? []
    }

    /// Returns whether a user is the channel owner.
    public func isOwner(channelId id: String, pubkey: String) -> Bool {
        let expr = ChannelMemberEntity.Properties.id == id
        let expr1 = ChannelMemberEntity.Properties.pubkey == pubkey
        let expr2 = ChannelMemberEntity.Properties._role == ChannelMemberRole.owner.rawValue
        let data: ChannelMemberEntity? = try? database.getObject(
            fromTable: currentTableName,
            where: expr && expr1 && expr2
        )
        return data != nil
    }

    /// Returns whether a user is an admin.
    public func isAdmin(channelId id: String, pubkey: String) -> Bool {
        let expr = ChannelMemberEntity.Properties.id == id
        let expr1 = ChannelMemberEntity.Properties.pubkey == pubkey
        let expr2 = ChannelMemberEntity.Properties._role == ChannelMemberRole.admin.rawValue
        let data: ChannelMemberEntity? = try? database.getObject(
            fromTable: currentTableName,
            where: expr && expr1 && expr2
        )
        return data != nil
    }

    /// Finds all channels a user has currently joined.
    public func find(pubkey: String) -> [ChannelMemberEntity] {
        let expr = ChannelMemberEntity.Properties.pubkey == pubkey
        let data: [ChannelMemberEntity]? = try? database.getObjects(
            fromTable: currentTableName,
            where: expr
        )
        return data ?? []
    }

    /// Finds a member's display name within the channel (ignores userAlias by default).
    /// Channel alias > name > displayName > pubkey.
    public func findChannelUserName(channelId: String, pubkey: String) -> String {
        return findChannelUserName(
            channelId: channelId,
            pubkey: pubkey,
            includeUserAlias: false
        )
    }

    /// Finds a member's display name for Message / Chat contexts (considers userAlias).
    /// User alias > channel alias > name > displayName > pubkey.
    public func findChannelUserNameForMessage(channelId: String, pubkey: String) -> String {
        return findChannelUserName(
            channelId: channelId,
            pubkey: pubkey,
            includeUserAlias: true
        )
    }

    private func findChannelUserName(
        channelId: String,
        pubkey: String,
        includeUserAlias: Bool
    ) -> String {
        let m = DatabaseTableName.userMetadata
        let cm = DatabaseTableName.channelMember
        let selected: [ResultColumnConvertible] = [
            UserMetadataEntity.Properties.alias.in(table: m),
            ChannelMemberEntity.Properties.alias.in(table: cm),
            UserMetadataEntity.Properties.name.in(table: m),
            UserMetadataEntity.Properties.displayName.in(table: m)
        ]
        // Query starting from the channel member table so the channel nickname isn't lost when the userMetadata row is missing.
        let subquery = ChannelMemberEntity.Properties.pubkey.in(table: cm) == UserMetadataEntity.Properties.pubkey.in(table: m)
        let joinClause = Join(with: cm).leftJoin(m).on(subquery)
        let statementSelect = StatementSelect().select(selected).from(joinClause).where(
            ChannelMemberEntity.Properties.id.in(table: cm) == channelId &&
                ChannelMemberEntity.Properties.pubkey.in(table: cm) == pubkey
        )
        let row = try? database.getRow(from: statementSelect)
        guard let row else {
            return UserMetadataOpr.shared.findAliasUserName(pubkey: pubkey, includeAlias: includeUserAlias)
        }
        let userAlias = row[0].stringValue
        let channelAlias = row[1].stringValue
        let name = row[2].stringValue
        let displayName = row[3].stringValue
        if includeUserAlias, userAlias.count > 0 {
            return userAlias
        } else if channelAlias.count > 0 {
            return channelAlias
        } else if name.count > 0 {
            return name
        } else if displayName.count > 0 {
            return displayName
        } else {
            return NostrUtils.shortenPubkey(pubkey)
        }
    }

    /// Returns whether the channel member exists.
    public func exist(id: String, pubkey: String) -> Bool {
        let statementSelect = StatementSelect().select(ChannelMemberEntity.Properties.pubkey)
        statementSelect.from(currentTableName)
        statementSelect.where(ChannelMemberEntity.Properties.id == id && ChannelMemberEntity.Properties.pubkey == pubkey)
        let data = try? database.getValue(from: statementSelect)

        return data != nil
    }
}
