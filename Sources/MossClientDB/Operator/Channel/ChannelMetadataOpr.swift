//
//  ChannelMetadataOpr.swift
//  MOSS
//

import Foundation
import MossKit
import WCDBSwift

/// Channel metadata operations.
public class ChannelMetadataOpr: BaseOperator {
    public static let shared = ChannelMetadataOpr()
    public let currentTableName = DatabaseTableName.channelMetadata

    private var channelNameFTSOpr: ChannelNameFTSOpr {
        return ChannelNameFTSOpr.shared
    }

    @discardableResult
    public func upsert(with dto: ChannelMetadataCommonDTO, isNotify: Bool = true) throws -> ChannelMetadataEntity {
        var entity: ChannelMetadataEntity?
        try database.run(transaction: { [self] _ in
            if let oldMetadataEntity = find(id: dto.id) {
                entity = oldMetadataEntity
                let newEntity = oldMetadataEntity

                newEntity.name = dto.name
                newEntity.avatarURL = dto.avatarURL ?? oldMetadataEntity.avatarURL
                newEntity.notice = dto.notice ?? oldMetadataEntity.notice
                newEntity.introduction = dto.introduction ?? oldMetadataEntity.introduction
                newEntity.memberCount = dto.memberCount
                newEntity.linkCode = dto.linkCode ?? oldMetadataEntity.linkCode
                newEntity.publicSearchEnabled = dto.publicSearchEnabled ?? oldMetadataEntity.publicSearchEnabled
                newEntity.allMuted = dto.allMuted ?? oldMetadataEntity.allMuted
                newEntity.disbanded = dto.disbanded
                newEntity.createdAt = dto.createdAt

                try database.insertOrReplace(newEntity, intoTable: currentTableName)
                entity = newEntity
            } else {
                let newEntity = ChannelMetadataEntity(
                    id: dto.id,
                    name: dto.name,
                    memberCount: dto.memberCount,
                    disbanded: dto.disbanded,
                    avatarURL: dto.avatarURL,
                    linkCode: dto.linkCode,
                    notice: dto.notice,
                    introduction: dto.introduction,
                    createdAt: dto.createdAt,
                    publicSearchEnabled: dto.publicSearchEnabled,
                    allMuted: dto.allMuted
                )
                try database.insertOrReplace(newEntity, intoTable: currentTableName)
                entity = newEntity
            }
        })
        guard let entity else { throw DatabaseOprError.entityNotFound }
        try? channelNameFTSOpr.upsert(channelMetadataEntity: entity)
        if isNotify {
            NotificationCenter.default.post(name: .ChannelMetadataEntityDidUpserted, object: entity.id)
        }
        return entity
    }
}

// MARK: - Write

extension ChannelMetadataOpr {
    /// Updates the channel notice.
    ///   - notice: May be `nil`.
    public func updateNotice(id: String, notice: String?) throws {
        guard let object = find(id: id) else {
            return
        }
        object.notice = notice
        try database.update(
            table: currentTableName,
            on: [ChannelMetadataEntity.Properties.notice],
            with: object,
            where: ChannelMetadataEntity.Properties.id == id
        )
        NotificationCenter.default.post(name: .ChannelMetadataEntityDidUpserted, object: object.id)
    }

    /// Updates the channel member count.
    public func updateMemberCount(
        id: String,
        memberCount: Int,
        isNotify: Bool = true
    ) throws {
        guard let object = find(id: id) else {
            return
        }
        object.memberCount = memberCount
        try database.update(
            table: currentTableName,
            on: [ChannelMetadataEntity.Properties.memberCount],
            with: object,
            where: ChannelMetadataEntity.Properties.id == id
        )
        if isNotify {
            NotificationCenter.default.post(name: .ChannelMetadataEntityDidUpserted, object: object.id)
        }
    }

    /// Updates channel info that applies only to me.
    public func updateExtraInfo(
        id: String,
        remark: String? = nil,
        saveToContacts: Bool? = nil,
        onScreenNames: Bool? = nil,
        publicSearchEnabled: Bool? = nil,
        allMuted: Bool? = nil,
        lastReadNoticeAt: Int64? = nil,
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
        if let publicSearchEnabled = publicSearchEnabled {
            object.publicSearchEnabled = publicSearchEnabled
        }
        if let allMuted = allMuted {
            object.allMuted = allMuted
        }
        if let lastReadNoticeAt {
            object.lastReadNoticeAt = lastReadNoticeAt
        }

        try database.update(
            table: currentTableName,
            on: [
                ChannelMetadataEntity.Properties.remark,
                ChannelMetadataEntity.Properties.saveToContacts,
                ChannelMetadataEntity.Properties.onScreenNames,
                ChannelMetadataEntity.Properties.publicSearchEnabled,
                ChannelMetadataEntity.Properties.allMuted,
                ChannelMetadataEntity.Properties.lastReadNoticeAt
            ],
            with: object,
            where: ChannelMetadataEntity.Properties.id == id
        )

        // Update FTS when the remark changes.
        if remark != nil {
            try? channelNameFTSOpr.upsert(channelMetadataEntity: object)
        }

        if isNotify {
            NotificationCenter.default.post(name: .ChannelMetadataEntityDidUpserted, object: object.id)
        }
    }

    /// Dissolves the channel.
    public func updateDisbanded(channelId id: String) throws {
        guard let object = find(id: id) else {
            return
        }
        object.disbanded = true
        try database.update(
            table: currentTableName,
            on: [ChannelMetadataEntity.Properties.disbanded],
            with: object,
            where: ChannelMetadataEntity.Properties.id == id
        )
    }
}

// MARK: - Read

extension ChannelMetadataOpr {
    /// Finds channel metadata.
    public func find(id: String) -> ChannelMetadataEntity? {
        let data: ChannelMetadataEntity? = try? database.getObject(
            fromTable: currentTableName,
            where: ChannelMetadataEntity.Properties.id == id
        )
        return data
    }

    /// Finds channel metadata in batch.
    public func find(ids: [String]) -> [ChannelMetadataEntity] {
        let data: [ChannelMetadataEntity]? = try? database.getObjects(
            fromTable: currentTableName,
            where: ChannelMetadataEntity.Properties.id.in(ids),
            orderBy: [ChannelMetadataEntity.Properties.createdAt.order(.descending)]
        )
        return data ?? []
    }

    /// Returns the channel's display name. Priority: remark > name > id.
    public func findRemarkName(id: String) -> String? {
        guard let metadata = find(id: id) else {
            return nil
        }
        if let remark = metadata.remark, remark.count > 0 {
            return remark
        } else if metadata.name.count > 0 {
            return metadata.name
        } else {
            return id
        }
    }

    /// Returns all channel metadata entities.
    public func list() -> [ChannelMetadataEntity] {
        let data: [ChannelMetadataEntity]? = try? database.getObjects(fromTable: currentTableName)
        return data ?? []
    }

    /// Returns all channels the current user is still a member of.
    public func listJoiningChannels() -> [ChannelMetadataEntity] {
        let channels = list()
        return channels.filter { channel in
            return ChannelMemberOpr.shared.findSelf(channelId: channel.id) != nil
        }
    }

    /// Returns all channel metadata entities whose saveToContacts is true.
    public func listSavedToContacts() -> [ChannelMetadataEntity] {
        let data: [ChannelMetadataEntity]? = try? database.getObjects(
            fromTable: currentTableName,
            where: ChannelMetadataEntity.Properties.saveToContacts == true
        )
        return data ?? []
    }
}
