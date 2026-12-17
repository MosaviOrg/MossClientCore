//
//  UserMetadataEntity.swift
//  MOSS
//

import Foundation
import MossKit
import WCDBSwift
import MossNostrKit

public let UserNameMaxLength = 32

public final class UserMetadataEntity: TableCodable {
    public let pubkey: String
    public var name: String?
    public var about: String?
    public var pictureURL: URL?
    public var website: URL?
    public var bannerPictureURL: URL?
    public var displayName: String?

    private var _gender: String?
    public var gender: UserGender? {
        get {
            guard let _gender else {
                return nil
            }
            return UserGender(rawValue: _gender) ?? UserGender.none
        }
        set {
            _gender = newValue?.rawValue
        }
    }

    public var location: String?
    public var deleted: Bool?
    /// The createdAt of the kind 0 event.
    public var createdAt: Int64?

    public var alias: String?
    public var remark: String?

    /// Time of the last kind 0 request.
    /// Updated regardless of whether event data exists.
    /// Not updated when the alias or remark changes.
    public var lastFetchAt: Int?

    public enum CodingKeys: String, CodingTableKey {
        // swiftlint:disable:next nesting
        public typealias Root = UserMetadataEntity
        case pubkey, name, about, website, location, deleted
        case createdAt = "created_at"
        case alias, remark
        case _gender = "gender"
        case pictureURL = "picture"
        case bannerPictureURL = "banner"
        case displayName = "display_name"
        case lastFetchAt = "last_fetch_at"

        public static let objectRelationalMapping = TableBinding(CodingKeys.self) {
            BindColumnConstraint(pubkey, isPrimary: true)
            BindColumnConstraint(name, defaultTo: "")
            BindColumnConstraint(displayName, defaultTo: "")
        }
    }

    public init(pubkey: String, userMetadata: UserMetadata? = nil, alias: String? = nil, remark: String? = nil) {
        self.pubkey = pubkey
        self.name = userMetadata?.name
        self.about = userMetadata?.about
        self.pictureURL = userMetadata?.pictureURL
        self.website = userMetadata?.website
        self.bannerPictureURL = userMetadata?.bannerPictureURL
        self.displayName = userMetadata?.displayName
        self.gender = userMetadata?.gender
        self.location = userMetadata?.location
        self.deleted = userMetadata?.deleted
        self.createdAt = userMetadata?.createdAt
        self.alias = alias
        self.remark = remark
    }
}

extension UserMetadataEntity {
    public var userName: String {
        if let displayName, displayName.count > 0 {
            return displayName
        } else if let name, name.count > 0 {
            return name
        } else {
            return NostrUtils.shortenPubkey(pubkey)
        }
    }

    public var userAlias: String? {
        if let alias, alias.count > 0 {
            return alias
        }
        return nil
    }

    public var aliasUserName: String {
        if let alias, alias.count > 0 {
            return alias
        } else {
            return userName
        }
    }
}

extension UserMetadataEntity: CustomStringConvertible {
    public var description: String {
        var result = "UserMetadataEntity: \n"
        result += "pubkey: \(pubkey)\n"
        result += "name: \(aliasUserName)"
        return result
    }
}
