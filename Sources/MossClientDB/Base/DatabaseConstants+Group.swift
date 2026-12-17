//
//  DatabaseConstants+Group.swift
//  MOSS
//

import Foundation
import MossKit

/// Group member role.
public enum GroupMemberRole: String {
    /// Regular member.
    case member = "0"
    /// Admin.
    case admin = "1"
    /// Group owner.
    case owner = "2"

    /// Creates a role from a string.
    public static func from(string: String?) -> GroupMemberRole {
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

public enum GroupKeyType: Int {
    case genkey = 0
    case adminkey = 1
}

/// DTO for common group metadata fields.
public struct GroupMetadataCommonDTO: Codable {
    public let id: String
    public let name: String?
    public let avatarURL: URL?
    public let notice: String?
    public let disbanded: Bool
    public let requireReview: Bool
    public let createdAt: Int64
    public let encryptedMetadata: [[String]]
    public let encryptPubkey: String
    public let version: String
    public let ver: Int

    public init(
        id: String,
        name: String?,
        avatarURL: URL?,
        notice: String?,
        disbanded: Bool,
        requireReview: Bool,
        createdAt: Int64,
        encryptedMetadata: [[String]],
        encryptPubkey: String,
        version: String,
        ver: Int
    ) {
        self.id = id
        self.name = name
        self.avatarURL = avatarURL
        self.notice = notice
        self.disbanded = disbanded
        self.requireReview = requireReview
        self.createdAt = createdAt
        self.encryptedMetadata = encryptedMetadata
        self.encryptPubkey = encryptPubkey
        self.version = version
        self.ver = ver
    }
}

/// Group member role DTO.
public struct GroupMemberRoleDTO {
    public let groupId: String
    public let pubkey: String
    public let role: GroupMemberRole

    public init(groupId: String, pubkey: String, role: GroupMemberRole) {
        self.groupId = groupId
        self.pubkey = pubkey
        self.role = role
    }
}

/// Group member DTO.
public struct GroupMemberDTO {
    public let groupId: String
    public let pubkey: String
    public let alias: String?
    public let orderIndex: Int
    public let memberVer: Int

    public init(groupId: String, pubkey: String, alias: String?, orderIndex: Int, memberVer: Int) {
        self.groupId = groupId
        self.pubkey = pubkey
        self.alias = alias
        self.orderIndex = orderIndex
        self.memberVer = memberVer
    }
}
