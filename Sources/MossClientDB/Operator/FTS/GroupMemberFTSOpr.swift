//
//  GroupMemberFTSOpr.swift
//  MOSS
//

import Foundation
import MossKit
import WCDBSwift

public class GroupMemberFTSOpr: BaseOperator {
    public static let shared = GroupMemberFTSOpr()
    public let currentTableName = DatabaseVirtualTableName.groupMemberFTS

    private var groupMemberOpr: GroupMemberOpr {
        return GroupMemberOpr.shared
    }
    private var userMetadataOpr: UserMetadataOpr {
        return UserMetadataOpr.shared
    }
    private var userNameFTSOpr: UserNameFTSOpr {
        return UserNameFTSOpr.shared
    }

    public func upsert(groupId: String, pubkey: String, alias: String) throws {
        if alias.isEmpty {
            try? delete(groupId: groupId, pubkey: pubkey)
            return
        }

        let object = GroupMemberFTSEntity(
            groupId: groupId,
            pubkey: pubkey,
            alias: alias
        )

        try database.run(transaction: { [weak self] _ in
            guard let self else { return }
            if self.find(groupId: groupId, pubkey: pubkey) != nil {
                // Update.
                try self.update(data: object)
            } else {
                // Insert.
                try self.insert(data: object)
            }
        })
    }

    /// Searches members across all groups.
    public func search(keyword: String) throws -> [(userMetadata: UserMetadataEntity, member: GroupMemberEntity)] {
        // Search the user metadata FTS table
        let users = try userNameFTSOpr._search(keyword: keyword)
        // Results found from contacts require querying all groups
        // Results found from contacts must exclude myself; otherwise searching for myself would return all groups
        let result1 = try findMember(pubkeys: users.filter { $0.pubkey != myPubkey }.map { $0.pubkey })

        // Search the group alias FTS table
        let groupMembers: [GroupMemberFTSEntity] = try search(keyword: keyword)

        // Take only one member per group
        var result2: [(userMetadata: UserMetadataEntity, member: GroupMemberEntity)] = []
        var fetchedGroupIds: Set<String> = []
        // Alias search doesn't need to exclude myself
        for member in groupMembers where !fetchedGroupIds.contains(member.groupId) {
            if let data = try? findMember(groupId: member.groupId, pubkeys: [member.pubkey]), data.count > 0 {
                result2 += data
                fetchedGroupIds.insert(member.groupId)
            }
        }

        let result = result1 + result2
        return result
    }

    /// Searches members of the specified group.
    public func search(groupId: String, keyword: String) throws -> [(userMetadata: UserMetadataEntity, member: GroupMemberEntity)] {
        // Search the metadata FTS table
        let users = try userNameFTSOpr._search(keyword: keyword)
        // Search the group alias FTS table
        let groupMembers: [GroupMemberFTSEntity] = try search(groupId: groupId, keyword: keyword)
        // Pubkeys from the search results
        var pubkeySet: Set<String> = []

        for user in users {
            pubkeySet.insert(user.pubkey)
        }
        for member in groupMembers {
            pubkeySet.insert(member.pubkey)
        }

        let result = try findMember(groupId: groupId, pubkeys: Array(pubkeySet))
        return result
    }

    /// Searches members of the specified group.
    private func search(groupId: String, keyword: String) throws -> [GroupMemberFTSEntity] {
        let tableColumn = Column(named: currentTableName)
        let expr1 = tableColumn.match("\(keyword)*")
        let expr2 = GroupMemberFTSEntity.Properties.groupId == groupId

        let objects: [GroupMemberFTSEntity] = try database.getObjects(fromTable: currentTableName, where: expr1 && expr2)
        return objects
    }

    /// Searches member aliases across all groups.
    private func search(keyword: String) throws -> [GroupMemberFTSEntity] {
        let tableColumn = Column(named: currentTableName)
        let expr1 = tableColumn.match("\(keyword)*")
        let objects: [GroupMemberFTSEntity] = try database.getObjects(fromTable: currentTableName, where: expr1)
        return objects
    }

    /// Queries user info for the specified pubkeys.
    public func findMember(groupId: String, pubkeys: [String]) throws -> [(userMetadata: UserMetadataEntity, member: GroupMemberEntity)] {
        let mb = DatabaseTableName.groupMember
        let m = DatabaseTableName.userMetadata

        let metadataProps = UserMetadataEntity.Properties.all.map {
            $0.in(table: m)
        }
        let memberProps = GroupMemberEntity.Properties.all.map {
            $0.in(table: mb)
        }

        let expr1 = GroupMemberEntity.Properties.pubkey.in(table: mb).in(pubkeys)
        let expr2 = GroupMemberEntity.Properties.id.in(table: mb) == groupId
        let expr3 = UserMetadataEntity.Properties.pubkey.in(table: m) == GroupMemberEntity.Properties.pubkey.in(table: mb)

        let multiSelect = try database.prepareMultiSelect(
            on: metadataProps + memberProps,
            fromTables: [m, mb]
        ).where(expr1 && expr2 && expr3)

        // Some pubkeys may have no userMetadata, so prepareMultiSelect can't find their data
        // These pubkeys need to be queried separately
        var result: [(userMetadata: UserMetadataEntity, member: GroupMemberEntity)] = []

        while let multiObject = try? multiSelect.nextMultiObject() {
            let metadata = multiObject[m] as? UserMetadataEntity
            let member = multiObject[mb] as? GroupMemberEntity

            if let metadata = metadata, let member = member {
                result.append((metadata, member))
            } else if let member = member {
                // userMetadata not found
                let metadata = UserMetadataEntity(pubkey: member.pubkey)
                result.append((metadata, member))
            }
        }
        return result
    }
    /// Queries group info and user info for the specified pubkeys.
    public func findMember(pubkeys: [String]) throws -> [(userMetadata: UserMetadataEntity, member: GroupMemberEntity)] {
        let mb = DatabaseTableName.groupMember
        let m = DatabaseTableName.userMetadata

        let metadataProps = UserMetadataEntity.Properties.all.map {
            $0.in(table: m)
        }
        let memberProps = GroupMemberEntity.Properties.all.map {
            $0.in(table: mb)
        }

        let expr1 = GroupMemberEntity.Properties.pubkey.in(table: mb).in(pubkeys)
        let expr3 = UserMetadataEntity.Properties.pubkey.in(table: m) == GroupMemberEntity.Properties.pubkey.in(table: mb)

        let multiSelect = try database.prepareMultiSelect(
            on: metadataProps + memberProps,
            fromTables: [m, mb]
        ).where(expr1 && expr3).group(by: GroupMemberEntity.Properties.id.in(table: mb))

        // Some pubkeys may have no userMetadata, so prepareMultiSelect can't find their data
        // These pubkeys need to be queried separately
        var result: [(userMetadata: UserMetadataEntity, member: GroupMemberEntity)] = []

        while let multiObject = try? multiSelect.nextMultiObject() {
            let metadata = multiObject[m] as? UserMetadataEntity
            let member = multiObject[mb] as? GroupMemberEntity

            if let metadata = metadata, let member = member {
                result.append((metadata, member))
            } else if let member = member {
                // userMetadata not found
                let metadata = UserMetadataEntity(pubkey: member.pubkey)
                result.append((metadata, member))
            }
        }
        return result
    }

    public func delete(groupId: String, pubkey: String) throws {
        try database.delete(
            fromTable: currentTableName,
            where: GroupMemberFTSEntity.Properties.groupId == groupId && GroupMemberFTSEntity.Properties.pubkey == pubkey
        )
    }

    public func delete(groupId: String, pubkeys: [String]) throws {
        try database.delete(
            fromTable: currentTableName,
            where: GroupMemberFTSEntity.Properties.groupId == groupId && GroupMemberFTSEntity.Properties.pubkey.in(pubkeys)
        )
    }

    /// Deletes all members of the specified group.
    public func deleteAll(groupId: String) throws {
        try database.delete(
            fromTable: currentTableName,
            where: GroupMemberFTSEntity.Properties.groupId == groupId
        )
    }

    private func find(groupId: String, pubkey: String) -> GroupMemberFTSEntity? {
        let data: GroupMemberFTSEntity? = try? database.getObject(
            fromTable: currentTableName,
            where: GroupMemberFTSEntity.Properties.pubkey == pubkey && GroupMemberFTSEntity.Properties.groupId == groupId
        )
        return data
    }

    private func insert(data: GroupMemberFTSEntity) throws {
        try database.insert(data, intoTable: currentTableName)
    }

    private func update(data object: GroupMemberFTSEntity) throws {
        try database.update(
            table: currentTableName,
            on: [
                GroupMemberFTSEntity.Properties.alias
            ],
            with: object,
            where: GroupMemberFTSEntity.Properties.pubkey == object.pubkey && GroupMemberFTSEntity.Properties.groupId == object.groupId
        )
    }
}
