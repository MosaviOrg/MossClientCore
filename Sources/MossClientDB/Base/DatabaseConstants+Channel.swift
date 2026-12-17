//
//  DatabaseConstants+Channel.swift
//  MOSS
//

import Foundation
import MossKit

/// Channel input limits.
public enum ChannelInputLimit {
    /// Maximum number of characters in a channel name.
    public static let nameMaxLength = 32
    /// Maximum number of characters in a channel description.
    public static let introductionMaxLength = 120
}

/// Channel member role.
public enum ChannelMemberRole: String {
    /// Regular member.
    case member = "0"
    /// Admin.
    case admin = "1"
    /// Channel owner.
    case owner = "2"

    /// Creates a role from a string.
    public static func from(string: String?) -> ChannelMemberRole {
        switch string {
        case "0":
            return .member
        case "1", "admin":
            return .admin
        case "2", "owner":
            return .owner
        default:
            return .member
        }
    }
}

/// DTO for common channel metadata fields.
public struct ChannelMetadataCommonDTO: Codable {
    public let id: String
    public let name: String
    public let avatarURL: URL?
    public let notice: String?
    public let introduction: String?
    public let memberCount: Int
    public let linkCode: String?
    public let publicSearchEnabled: Bool?
    public let allMuted: Bool?
    public let disbanded: Bool
    public let createdAt: Int64

    public init(
        id: String,
        name: String,
        avatarURL: URL?,
        notice: String?,
        introduction: String?,
        memberCount: Int,
        linkCode: String?,
        publicSearchEnabled: Bool? = nil,
        allMuted: Bool? = nil,
        disbanded: Bool,
        createdAt: Int64
    ) {
        self.id = id
        self.name = name
        self.avatarURL = avatarURL
        self.notice = notice
        self.introduction = introduction
        self.memberCount = memberCount
        self.linkCode = linkCode
        self.publicSearchEnabled = publicSearchEnabled
        self.allMuted = allMuted
        self.disbanded = disbanded
        self.createdAt = Self.normalizedCreatedAt(createdAt)
    }

    /// The backend may return a 13-digit millisecond timestamp; convert it to seconds before persisting.
    private static func normalizedCreatedAt(_ createdAt: Int64) -> Int64 {
        if (1_000_000_000_000...9_999_999_999_999).contains(createdAt) {
            return createdAt / 1_000
        }
        return createdAt
    }
}

/// Channel member role DTO.
public struct ChannelMemberRoleDTO {
    public let channelId: String
    public let pubkey: String
    public let role: ChannelMemberRole

    public init(channelId: String, pubkey: String, role: ChannelMemberRole) {
        self.channelId = channelId
        self.pubkey = pubkey
        self.role = role
    }
}

/// Channel member DTO.
public struct ChannelMemberDTO {
    public let channelId: String
    public let pubkey: String
    public let alias: String?
    public let isHidden: Bool?

    public init(
        channelId: String,
        pubkey: String,
        alias: String?,
        isHidden: Bool? = nil
    ) {
        self.channelId = channelId
        self.pubkey = pubkey
        self.alias = alias
        self.isHidden = isHidden
    }
}
