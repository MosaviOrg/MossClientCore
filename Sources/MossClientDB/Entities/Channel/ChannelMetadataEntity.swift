//
//  ChannelMetadataEntity.swift
//  MOSS
//

import Foundation
import MossKit
import WCDBSwift

/// Channel metadata.
public final class ChannelMetadataEntity: TableCodable {
    /// Channel ID.
    public let id: String

    /// Channel name (required).
    public var name: String
    /// Member count (required).
    public var memberCount: Int
    /// Whether the channel is dissolved (required).
    public var disbanded: Bool

    /// Channel avatar.
    public var avatarURL: URL?
    /// Share link code (stores only the code, not the full URL).
    public var linkCode: String?
    /// Channel remark.
    public var remark: String?

    /// Channel notice data structure as a JSON string.
    public var notice: String?
    /// Channel description.
    public var introduction: String?
    /// Channel creation time.
    public var createdAt: Int64?

    /// Saved to contacts.
    public var saveToContacts: Bool?

    /// Whether the chat screen shows member nicknames.
    public var onScreenNames: Bool?

    /// Whether the channel can be found by search in the square.
    public var publicSearchEnabled: Bool?

    /// Whether all members are muted.
    public var allMuted: Bool?

    /// Timestamp of the last time the notice was read.
    public var lastReadNoticeAt: Int64?

    public enum CodingKeys: String, CodingTableKey {
        // swiftlint:disable:next nesting
        public typealias Root = ChannelMetadataEntity
        case id
        case name
        case memberCount = "member_count"
        case disbanded
        case avatarURL = "picture"
        /// Keeps the old column name to avoid database migration risk; the stored value is now linkCode.
        case linkCode = "share_short_link"
        case remark
        case notice
        case introduction
        case createdAt = "created_at"
        case saveToContacts = "save_to_contacts"
        case onScreenNames = "on_screen_names"
        case publicSearchEnabled = "public_search_enabled"
        case allMuted = "all_muted"
        case lastReadNoticeAt = "last_read_notice_at"

        public static let objectRelationalMapping = TableBinding(CodingKeys.self) {
            BindColumnConstraint(id, isPrimary: true)
            BindColumnConstraint(name, isNotNull: true, defaultTo: "")
            BindColumnConstraint(memberCount, isNotNull: true, defaultTo: 0)
            BindColumnConstraint(disbanded, isNotNull: true, defaultTo: false)
        }
    }

    public init(
        id: String,
        name: String,
        memberCount: Int,
        disbanded: Bool,
        avatarURL: URL? = nil,
        linkCode: String? = nil,
        remark: String? = nil,
        notice: String? = nil,
        introduction: String? = nil,
        createdAt: Int64? = nil,
        saveToContacts: Bool? = nil,
        onScreenNames: Bool? = nil,
        publicSearchEnabled: Bool? = nil,
        allMuted: Bool? = nil,
        lastReadNoticeAt: Int64? = nil
    ) {
        self.id = id
        self.name = name
        self.memberCount = memberCount
        self.disbanded = disbanded
        self.avatarURL = avatarURL
        self.linkCode = linkCode
        self.remark = remark
        self.notice = notice
        self.introduction = introduction
        self.createdAt = createdAt
        self.saveToContacts = saveToContacts
        self.onScreenNames = onScreenNames ?? true
        self.publicSearchEnabled = publicSearchEnabled ?? false
        self.allMuted = allMuted ?? false
        self.lastReadNoticeAt = lastReadNoticeAt
    }
}

extension ChannelMetadataEntity: CustomStringConvertible {
    public var channelName: String {
        if let remark, remark.count > 0 {
            return remark
        } else if name.count > 0 {
            return name
        } else {
            return id
        }
    }

    /// The channel owner and admins are exempt from mute-all; only regular members have send/forward entry points disabled.
    public var isAllMutedForSelf: Bool {
        guard allMuted == true else {
            return false
        }
        return ChannelMemberOpr.shared.findSelf(channelId: id)?.role == .member
    }

    public var description: String {
        """
        ChannelMetadataEntity:
            id: \(id)
            name: \(name)
            createdAt: \(createdAt ?? 0)
        """
    }
}
