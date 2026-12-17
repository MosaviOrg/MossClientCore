//
//  GroupMetadataEntity.swift
//  MOSS
//

import Foundation
import MossKit
import WCDBSwift

/// Group metadata.
public final class GroupMetadataEntity: TableCodable {
    /// Group ID.
    public let id: String

    public var name: String?
    public var avatarURL: URL?

    /// Group notice data structure ``GroupNotice`` as a JSON string.
    public var notice: String?

    /// Whether the group is dissolved.
    public var disbanded: Bool?
    /// Whether joining requires approval.
    public var requireReview: Bool?

    /// Group remark.
    public var remark: String?
    public var createdAt: Int64?

    /// Encrypted group metadata key-value pairs as a 2D array; the first element is the key, the second is the value.
    public var encryptedMetadata: [[String]]
    /// Group encryption public key, used to decrypt encrypted_metadata.
    public var encryptPubkey: String
    /// Minimum app version supported by the group.
    public var version: String
    /// Group metadata version number.
    public var ver: Int

    /// Saved to contacts.
    public var saveToContacts: Bool?

    /// Whether the chat screen shows group member nicknames.
    public var onScreenNames: Bool?

    /// Timestamp of the last time the notice was read.
    public var lastReadNoticeAt: Int64?

    /// Timestamp of the last time group join applications were read.
    public var lastReadApplyAt: Int64?

    public enum CodingKeys: String, CodingTableKey {
        // swiftlint:disable:next nesting
        public typealias Root = GroupMetadataEntity
        case id
        case name, notice, disbanded, remark
        case avatarURL = "picture"
        case createdAt = "created_at"
        case saveToContacts = "save_to_contacts"
        case onScreenNames = "on_screen_names"
        case lastReadNoticeAt = "last_read_notice_at"
        case lastReadApplyAt = "last_read_apply_at"
        case requireReview = "require_review"
        case encryptedMetadata = "encrypted_metadata"
        case encryptPubkey = "encrypt_pubkey"
        case version
        case ver

        public static let objectRelationalMapping = TableBinding(CodingKeys.self) {
            BindColumnConstraint(id, isPrimary: true)
            BindColumnConstraint(requireReview, isNotNull: true, defaultTo: true)
            BindColumnConstraint(encryptedMetadata, isNotNull: true, defaultTo: [[String]]())
            BindColumnConstraint(encryptPubkey, isNotNull: true, defaultTo: "")
            BindColumnConstraint(version, isNotNull: true, defaultTo: "0.0.0")
            BindColumnConstraint(ver, isNotNull: true, defaultTo: 0)
            BindIndex(encryptPubkey, namedWith: "_group_metadata_encrypt_pubkey_index")
        }
    }

    public init(
        id: String,
        name: String? = nil,
        avatarURL: URL? = nil,
        notice: String? = nil,
        disbanded: Bool? = nil,
        remark: String? = nil,
        createdAt: Int64? = nil,
        saveToContacts: Bool? = nil,
        onScreenNames: Bool? = nil,
        requireReview: Bool? = nil,
        encryptedMetadata: [[String]] = [],
        encryptPubkey: String = "",
        version: String? = nil,
        ver: Int = 0
    ) {
        self.id = id
        self.name = name
        self.avatarURL = avatarURL
        self.notice = notice
        self.disbanded = disbanded
        self.remark = remark
        self.createdAt = createdAt
        self.saveToContacts = saveToContacts
        self.onScreenNames = onScreenNames ?? true
        self.requireReview = requireReview

        self.requireReview = requireReview ?? true
        self.encryptedMetadata = encryptedMetadata
        self.encryptPubkey = encryptPubkey
        self.version = version ?? "0.0.0"
        self.ver = ver
    }
}

extension GroupMetadataEntity: CustomStringConvertible {
    public var groupName: String {
        if let remark, remark.count > 0 {
            return remark
        } else if let name {
            return name
        } else {
            return id
        }
    }
    public var description: String {
        """
        GroupMetadataEntity:
            id: \(id)
            name: \(name ?? "nil")
            ver: \(ver)
            createdAt: \(createdAt ?? 0)
        """
    }
}
