//
//  GroupMetadataOpr.swift
//  MOSS
//

import Foundation
import MossKit
import MossNostrKit
import WCDBSwift

/// Group metadata operations.
public class GroupMetadataOpr: BaseOperator {
    public static let shared = GroupMetadataOpr()
    public let currentTableName = DatabaseTableName.groupMetadata

    private var groupNameFTSOpr: GroupNameFTSOpr {
        return GroupNameFTSOpr.shared
    }

    @discardableResult
    public func upsert(with dto: GroupMetadataCommonDTO, isNotify: Bool = true) throws -> GroupMetadataEntity {
        var entity: GroupMetadataEntity?
        try database.run(transaction: { [self] _ in
            if let oldMetadataEntity = find(id: dto.id) {
                entity = oldMetadataEntity
                // Compare versions and keep the newer one.
                if oldMetadataEntity.ver > dto.ver {
                    return
                }
                let newEntity = oldMetadataEntity

                newEntity.name = dto.name
                newEntity.avatarURL = dto.avatarURL ?? oldMetadataEntity.avatarURL
                newEntity.notice = dto.notice ?? oldMetadataEntity.notice
                newEntity.disbanded = dto.disbanded
                newEntity.requireReview = dto.requireReview
                newEntity.createdAt = dto.createdAt
                newEntity.encryptedMetadata = dto.encryptedMetadata
                newEntity.encryptPubkey = dto.encryptPubkey
                newEntity.version = dto.version
                newEntity.ver = dto.ver

                try database.insertOrReplace(newEntity, intoTable: currentTableName)
                entity = newEntity
            } else {
                let newEntity = GroupMetadataEntity(
                    id: dto.id,
                    name: dto.name,
                    avatarURL: dto.avatarURL,
                    notice: dto.notice,
                    disbanded: dto.disbanded,
                    createdAt: dto.createdAt,
                    requireReview: dto.requireReview,
                    encryptedMetadata: dto.encryptedMetadata,
                    encryptPubkey: dto.encryptPubkey,
                    version: dto.version,
                    ver: dto.ver
                )
                try database.insertOrReplace(newEntity, intoTable: currentTableName)
                entity = newEntity
            }
        })
        guard let entity else { throw DatabaseOprError.entityNotFound }
        try? groupNameFTSOpr.upsert(groupMetadataEntity: entity)
        if isNotify {
            NotificationCenter.default.post(name: .GroupMetadataEntityDidUpserted, object: entity.id)
        }
        return entity
    }

    /// Updates only the version number without changing other fields; the new version must be greater than the current one.
    /// When only admins are updated, other fields stay the same but the version still needs to be bumped.
    public func updateVer(id: String, ver: Int) throws {
        try database.update(
            table: currentTableName,
            on: [GroupMetadataEntity.Properties.ver],
            with: [ver],
            where: GroupMetadataEntity.Properties.id == id && GroupMetadataEntity.Properties.ver < ver
        )
    }

    /// Updates the group announcement.
    ///   - notice: May be `nil`.
    public func updateNotice(id: String, notice: String?) throws {
        guard let object = find(id: id) else {
            return
        }
        object.notice = notice
        try database.update(
            table: currentTableName,
            on: [GroupMetadataEntity.Properties.notice],
            with: object,
            where: GroupMetadataEntity.Properties.id == id
        )
        NotificationCenter.default.post(name: .GroupMetadataEntityDidUpserted, object: object.id)
    }

    /// Updates group info that applies only to the current user.
    public func updateExtraInfo(
        id: String,
        remark: String? = nil,
        saveToContacts: Bool? = nil,
        onScreenNames: Bool? = nil,
        lastReadNoticeAt: Int64? = nil,
        lastReadApplyAt: Int64? = nil,
        isNotify: Bool = true
    ) throws {
        guard let object = find(id: id) else {
            return
        }
        if let remark {
            object.remark = remark
        }
        if let saveToContacts = saveToContacts {
            object.saveToContacts = saveToContacts
        }
        if let onScreenNames = onScreenNames {
            object.onScreenNames = onScreenNames
        }
        if let lastReadNoticeAt {
            object.lastReadNoticeAt = lastReadNoticeAt
        }
        if let lastReadApplyAt {
            object.lastReadApplyAt = lastReadApplyAt
        }
        try database.update(
            table: currentTableName,
            on: [
                GroupMetadataEntity.Properties.remark,
                GroupMetadataEntity.Properties.saveToContacts,
                GroupMetadataEntity.Properties.onScreenNames,
                GroupMetadataEntity.Properties.lastReadNoticeAt,
                GroupMetadataEntity.Properties.lastReadApplyAt
            ],
            with: object,
            where: GroupMetadataEntity.Properties.id == id
        )
        // Update FTS when the remark changes.
        if remark != nil {
            try? groupNameFTSOpr.upsert(groupMetadataEntity: object)
        }

        if isNotify {
            NotificationCenter.default.post(name: .GroupMetadataEntityDidUpserted, object: object.id)
        }
    }

    /// Dissolves the group.
    public func updateDisbanded(groupId id: String) throws {
        guard let object = find(id: id) else {
            return
        }
        object.disbanded = true
        try? database.update(
            table: currentTableName,
            on: [GroupMetadataEntity.Properties.disbanded],
            with: object,
            where: GroupMetadataEntity.Properties.id == id
        )
    }

    /// Finds group metadata.
    public func find(id: String) -> GroupMetadataEntity? {
        let data: GroupMetadataEntity? = try? database.getObject(fromTable: currentTableName, where: GroupMetadataEntity.Properties.id == id)

        return data
    }
    /// Finds group metadata in batch.
    public func find(ids: [String]) -> [GroupMetadataEntity] {
        let data: [GroupMetadataEntity]? = try? database.getObjects(
            fromTable: currentTableName,
            where: GroupMetadataEntity.Properties.id.in(ids),
            orderBy: [GroupMetadataEntity.Properties.createdAt.order(.descending)]
        )
        if let data {
            return data
        } else {
            return []
        }
    }

    /// Returns the group metadata version; returns 0 for a group that does not exist.
    public func findVer(id: String) -> Int {
        let statementSelect = StatementSelect().select(GroupMetadataEntity.Properties.ver)
        statementSelect.from(currentTableName)
        statementSelect.where(GroupMetadataEntity.Properties.id == id)
        let data = try? database.getValue(from: statementSelect)

        return data?.intValue ?? 0
    }

    /// Returns group metadata versions; supports batch queries.
    /// - Returns: A dictionary keyed by group ID with version numbers as values; groups not found are omitted.
    public func findVer() -> [String: Int] {
        var result: [String: Int] = [:]
        let statementSelect = StatementSelect().select(GroupMetadataEntity.Properties.id, GroupMetadataEntity.Properties.ver)
        statementSelect.from(currentTableName)

        let rows = try? database.getRows(from: statementSelect)
        // rows = [ ["group id 1", 1], ["group id 2", 2] ]
        for row in rows ?? [] {
            let id = row[0].stringValue
            let ver = row[1].intValue
            result[id] = ver
        }

        return result
    }

    /// Returns the group display name, by priority: remark > name > id.
    public func findRemarkName(id: String) -> String? {
        guard let metadata = find(id: id) else {
            return nil
        }
        if let remark = metadata.remark, remark.count > 0 {
            return remark
        } else if let name = metadata.name, name.count > 0 {
            return name
        } else {
            return id
        }
    }

    /// Returns all group metadata entities.
    public func list() -> [GroupMetadataEntity] {
        let data: [GroupMetadataEntity]? = try? database.getObjects(fromTable: currentTableName)
        return data ?? []
    }

    /// Returns all groups the current user is still a member of.
    public func listJoiningGroups() -> [GroupMetadataEntity] {
        let list = list()
        return list.filter { group in
            return GroupMemberOpr.shared.findSelf(groupId: group.id) != nil
        }
    }

    /// Returns all group metadata entities whose saveToContacts is true.
    public func listSavedToContacts() -> [GroupMetadataEntity] {
        let data: [GroupMetadataEntity]? = try? database.getObjects(
            fromTable: currentTableName,
            where: GroupMetadataEntity.Properties.saveToContacts == true
        )
        return data ?? []
    }
}
