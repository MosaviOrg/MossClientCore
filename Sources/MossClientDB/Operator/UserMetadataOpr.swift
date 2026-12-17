//
//  UserMetadataOpr.swift
//  MOSS
//

import Foundation
import MossKit
import MossNostrKit
import WCDBSwift

/// The userInfo key for the full Metadata in User Metadata write notifications.
/// The notification object remains the pubkey so existing observers are not affected.
public let UserMetadataEntityDidUpsertMetadataKey = "user_metadata"

public class UserMetadataOpr: BaseOperator {
    public static let shared = UserMetadataOpr()

    public let currentTableName = DatabaseTableName.userMetadata

    private var userNameFTSOpr: UserNameFTSOpr {
        return UserNameFTSOpr.shared
    }

    @discardableResult
    public func updateMetadataIntoDb(
        pubkey: String,
        metadata newMetadata: UserMetadata? = nil,
        isNotify: Bool = true
    ) -> UserMetadataEntity? {
        let entity = UserMetadataOpr.shared.find(pubkey: pubkey)
        // Only newer Metadata replaces the database entity, and the notification carries only the data actually applied.
        let shouldUpdateMetadata = newMetadata != nil
            && (entity == nil || Int(entity?.createdAt ?? 0) < Int(newMetadata?.createdAt ?? 0))
        let newEntity = mergeMetadata(pubkey: pubkey, newMetadata: newMetadata, toEntity: entity)
        if newMetadata != nil {
            // If metadata was updated, update lastFetchAt.
            newEntity.lastFetchAt = Date().currentTimestamp
        }
        try? insert(newEntity)
        if isNotify {
            postNotification(pubkey: pubkey, entity: newEntity, metadata: shouldUpdateMetadata ? newMetadata : nil)
        }
        return newEntity
    }

    /// Inserts a user record, or updates the user's local alias and remark.
    /// - Parameters:
    ///   - pubkey: Hex-encoded public key string.
    ///   - alias: The entity alias; may be `nil`.
    ///   - remark: The entity remark; may be `nil`.
    public func upsert(
        pubkey: String,
        alias: String? = nil,
        remark: String? = nil,
        isNotify: Bool = true
    ) throws {
        var object: UserMetadataEntity
        if let _object = find(pubkey: pubkey) {
            object = try update(oldData: _object, alias: alias, remark: remark)
        } else {
            // Insert if it does not exist.
            object = UserMetadataEntity(pubkey: pubkey, alias: alias, remark: remark)
            try insert(object)
        }
        if isNotify {
            postNotification(pubkey: pubkey, entity: object, metadata: nil)
        }
    }

    /// Finds the user's display name by public key.
    /// - Parameters:
    ///   - pubkey: The user's public key.
    ///   - includeAlias: When `true`, returns the alias (or userName if the alias is empty); when `false`, returns only userName.
    /// - Returns: The display name; a shortened public key if the user is not found, or an empty string if the public key is `nil`.
    public func findAliasUserName(pubkey: String?, includeAlias: Bool = true) -> String {
        guard let pubkey else {
            return ""
        }
        guard let userEntity = UserMetadataOpr.shared.find(pubkey: pubkey) else {
            return NostrUtils.shortenPubkey(pubkey)
        }
        if includeAlias {
            return userEntity.aliasUserName
        } else {
            return userEntity.userName
        }
    }

    /// Finds the user's avatar URL by public key.
    public func findAvatarUrl(pubkey: String?) -> URL? {
        guard let pubkey else {
            return nil
        }
        let userEntity = UserMetadataOpr.shared.find(pubkey: pubkey)
        return userEntity?.pictureURL
    }

    /// Finds user metadata by public key.
    /// - Parameter pubkey: Hex-encoded public key string.
    /// - Returns: The user metadata entity, or `nil`.
    public func find(pubkey: String) -> UserMetadataEntity? {
        let data: UserMetadataEntity? = try? database.getObject(fromTable: currentTableName, where: UserMetadataEntity.Properties.pubkey == pubkey)

        return data
    }

    public func find(pubkeys: [String]) -> [UserMetadataEntity] {
        let data: [UserMetadataEntity]? = try? database.getObjects(fromTable: currentTableName, where: UserMetadataEntity.Properties.pubkey.in(pubkeys))
        if let data {
            return data
        } else {
            return []
        }
    }

    /// Returns all user metadata.
    public func findAll() -> [UserMetadataEntity] {
        let data: [UserMetadataEntity]? = try? database.getObjects(fromTable: currentTableName)
        if let data {
            return data
        } else {
            return []
        }
    }

    // MARK: - Private Methods

    private func mergeMetadata(pubkey: String, newMetadata: UserMetadata?, toEntity oldEntity: UserMetadataEntity?) -> UserMetadataEntity {
        if let newMetadata, let oldEntity, Int(oldEntity.createdAt ?? 0) >= Int(newMetadata.createdAt ?? 0) {
            // Compare createdAt and keep the newest data.
            return oldEntity
        } else if let newMetadata {
            // userMetadata has a value: create a new entity.
            return UserMetadataEntity(pubkey: pubkey, userMetadata: newMetadata, alias: oldEntity?.alias, remark: oldEntity?.remark)
        } else if let oldEntity {
            // Return the entity.
            return oldEntity
        } else {
            // If there is no data in the database, return a new entity.
            return UserMetadataEntity(pubkey: pubkey)
        }
    }

    private func postNotification(pubkey: String, entity: UserMetadataEntity, metadata: UserMetadata?) {
        // Update the Latin-letter index of the contact entity.
        if let latin = entity.aliasUserName.latinString() {
            try? ContactOpr.shared.updateNameLatin(pubkey: pubkey, value: latin)
        }
        // Include the full data on Metadata updates so observers like Account that need all fields don't have to rebuild it from the database entity.
        var userInfo: [AnyHashable: Any]?
        if let metadata {
            userInfo = [UserMetadataEntityDidUpsertMetadataKey: metadata]
        }
        NotificationCenter.default.post(name: .UserMetadataEntityDidUpserted, object: pubkey, userInfo: userInfo)
    }

    /// Updates the local alias and remark of an existing user.
    private func update(
        oldData: UserMetadataEntity,
        alias: String? = nil,
        remark: String? = nil
    ) throws -> UserMetadataEntity {
        let pubkey = oldData.pubkey
        var object = oldData
        if let alias {
            object.alias = alias
        }
        if let remark {
            object.remark = remark
        }

        try database.update(
            table: currentTableName,
            on: [UserMetadataEntity.Properties.alias, UserMetadataEntity.Properties.remark],
            with: object,
            where: UserMetadataEntity.Properties.pubkey == pubkey
        )
        try? userNameFTSOpr.upsert(userMetadataEntity: object)
        return object
    }

    private func insert(_ data: UserMetadataEntity) throws {
        try database.insertOrReplace(data, intoTable: currentTableName)
        try? userNameFTSOpr.upsert(userMetadataEntity: data)
    }
}
