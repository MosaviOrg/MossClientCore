//
//  NotificationMessage+Info.swift
//  MOSS
//

import Foundation
import MossKit

public protocol NotificationMessageInfo: Codable {
    static var typeName: String { get }
}

extension NotificationMessage {
    /// Generic notification body.
    public struct PlaintextInfo: NotificationMessageInfo {
        public static var typeName: String = "plaintext"
        /// Text displayed as-is, without localization.
        public let text: String

        public init(text: String) {
            self.text = text
        }
    }

    /// Empty info structure used by locally inserted notifications.
    public struct EmptyInfo: NotificationMessageInfo {
        public static var typeName: String = ""

        public init() {}
    }

    public struct CreateInfo: NotificationMessageInfo {
        public static var typeName: String = "create"
        public var founder: String
        public var groupName: String

        public init(founder: String, groupName: String) {
            self.founder = founder
            self.groupName = groupName
        }
    }

    public struct RenameInfo: NotificationMessageInfo {
        public static var typeName: String = "rename"
        public var founder: String
        public var groupName: String

        public init(founder: String, groupName: String) {
            self.founder = founder
            self.groupName = groupName
        }
    }

    public struct AddInfo: NotificationMessageInfo {
        public static var typeName: String = "add"
        public var founder: String
        public var username: String
        public var number: Int /// number is pubkeys count - 1
        public var pubkeys: [String]

        public init(founder: String, username: String, number: Int, pubkeys: [String]) {
            self.founder = founder
            self.username = username
            self.number = number
            self.pubkeys = pubkeys
        }
    }

    public struct RemoveInfo: NotificationMessageInfo {
        public static var typeName: String = "remove"
        public var founder: String
        public var username: String
        public var number: Int /// number is pubkeys count - 1
        public var pubkeys: [String]

        public init(founder: String, username: String, number: Int, pubkeys: [String]) {
            self.founder = founder
            self.username = username
            self.number = number
            self.pubkeys = pubkeys
        }
    }

    public struct LeaveInfo: NotificationMessageInfo {
        public static var typeName: String = "leave"
        public var username: String
        public var pubkeys: [String]

        public init(username: String, pubkeys: [String]) {
            self.username = username
            self.pubkeys = pubkeys
        }
    }

    public struct DisbandedInfo: NotificationMessageInfo {
        public static var typeName: String = "disbanded"
        public var founder: String

        public init(founder: String) {
            self.founder = founder
        }
    }

    public struct JoinInfo: NotificationMessageInfo {
        public static var typeName: String = "join"
        public var username: String
        public var pubkey: String

        public init(username: String, pubkey: String) {
            self.username = username
            self.pubkey = pubkey
        }
    }

    /// Admin added notification.
    public struct AddAdminInfo: NotificationMessageInfo {
        public static var typeName: String = "addAdmin"
        public var ownerName: String       // Group owner name
        public var adminNames: [String]    // Names of members added as admins
        public var adminPubkeys: [String]  // Pubkeys of members added as admins

        public init(ownerName: String, adminNames: [String], adminPubkeys: [String]) {
            self.ownerName = ownerName
            self.adminNames = adminNames
            self.adminPubkeys = adminPubkeys
        }

        public var adminNameString: String { // Joined names of members added as admins
            return adminNames.joined(separator: ", ")
        }
    }

    /// Admin removed notification.
    public struct RemoveAdminInfo: NotificationMessageInfo {
        public static var typeName: String = "removeAdmin"
        public var ownerName: String       // Group owner name
        public var adminNames: [String]    // Names of members removed as admins
        public var adminPubkeys: [String]  // Pubkeys of members removed as admins

        public init(ownerName: String, adminNames: [String], adminPubkeys: [String]) {
            self.ownerName = ownerName
            self.adminNames = adminNames
            self.adminPubkeys = adminPubkeys
        }

        public var adminNameString: String { // Joined names of members removed from admins
            return adminNames.joined(separator: ",")
        }
    }

    /// Group ownership transfer notification.
    public struct ChangeOwnerInfo: NotificationMessageInfo {
        public static var typeName: String = "changeOwner"
        public var newOwnerPubkey: String      // New group owner pubkey
        public var newOwnerName: String        // New group owner name

        public init(newOwnerPubkey: String, newOwnerName: String) {
            self.newOwnerPubkey = newOwnerPubkey
            self.newOwnerName = newOwnerName
        }
    }

    /// Channel created notification.
    public struct ChannelCreatedInfo: NotificationMessageInfo {
        public static var typeName: String = "channelCreated"
        public var username: String
        public var channelName: String

        public init(username: String, channelName: String) {
            self.username = username
            self.channelName = channelName
        }
    }

    /// Notification for members invited to join the channel immediately.
    public struct ChannelInviteesJoinedInfo: NotificationMessageInfo {
        public static var typeName: String = "channelInviteesJoined"
        public var username: String
        public var operatorUsername: String
        public var operatorPubkey: String?
        public var number: Int
        public var hasPending: Bool
        public var pubkeys: [String]

        public init(
            username: String,
            operatorUsername: String,
            operatorPubkey: String?,
            number: Int,
            hasPending: Bool,
            pubkeys: [String]
        ) {
            self.username = username
            self.operatorUsername = operatorUsername
            self.operatorPubkey = operatorPubkey
            self.number = number
            self.hasPending = hasPending
            self.pubkeys = pubkeys
        }
    }

    /// Notification for publicly joining the channel via the preview page.
    public struct ChannelPreviewJoinedInfo: NotificationMessageInfo {
        public static var typeName: String = "channelPreviewJoined"
        public var username: String
        public var pubkey: String

        public init(username: String, pubkey: String) {
            self.username = username
            self.pubkey = pubkey
        }
    }

    /// Notification for joining the channel hidden via the preview page.
    public struct ChannelPreviewJoinedAnonInfo: NotificationMessageInfo {
        public static var typeName: String = "channelPreviewJoinedAnon"

        public init() {}
    }

    /// Channel member removed notification.
    public struct ChannelMemberRemovedInfo: NotificationMessageInfo {
        public static var typeName: String = "channelMemberRemoved"
        public var username: String?
        public var number: Int
        public var allAnonymous: Bool

        public init(username: String?, number: Int, allAnonymous: Bool) {
            self.username = username
            self.number = number
            self.allAnonymous = allAnonymous
        }
    }

    /// Channel name changed notification.
    public struct ChannelNameChangedInfo: NotificationMessageInfo {
        public static var typeName: String = "channelNameChanged"
        public var username: String
        public var channelName: String

        public init(username: String, channelName: String) {
            self.username = username
            self.channelName = channelName
        }
    }

    /// Channel description changed notification.
    public struct ChannelDescChangedInfo: NotificationMessageInfo {
        public static var typeName: String = "channelDescChanged"
        public var username: String

        public init(username: String) {
            self.username = username
        }
    }

    /// Notification for voluntarily leaving the channel.
    public struct ChannelMemberLeftInfo: NotificationMessageInfo {
        public static var typeName: String = "channelMemberLeft"
        public var username: String

        public init(username: String) {
            self.username = username
        }
    }

    /// Channel admin added notification.
    public struct ChannelAdminAddedInfo: NotificationMessageInfo {
        public static var typeName: String = "channelAdminAdded"
        public var ownerPubkey: String
        public var admins: [ChannelAdminAddedAdminInfo]

        public init(ownerPubkey: String, admins: [ChannelAdminAddedAdminInfo]) {
            self.ownerPubkey = ownerPubkey
            self.admins = admins
        }

        /// Joined names of members added as channel admins.
        public var adminNameString: String {
            return admins.map { $0.username }.joined(separator: ", ")
        }
    }

    /// Channel admin removed notification.
    public struct ChannelAdminRemovedInfo: NotificationMessageInfo {
        public static var typeName: String = "channelAdminRemoved"
        public var username: String
        public var ownerPubkey: String
        public var removedAdminPubkey: String

        public init(username: String, ownerPubkey: String, removedAdminPubkey: String) {
            self.username = username
            self.ownerPubkey = ownerPubkey
            self.removedAdminPubkey = removedAdminPubkey
        }
    }

    /// Channel ownership transfer notification.
    public struct ChannelOwnerTransferredInfo: NotificationMessageInfo {
        public static var typeName: String = "channelOwnerTransferred"
        public var username: String
        public var pubkey: String

        public init(username: String, pubkey: String) {
            self.username = username
            self.pubkey = pubkey
        }
    }

    /// Channel mute-all enabled notification.
    public struct ChannelMuteAllEnabledInfo: NotificationMessageInfo {
        public static var typeName: String = "channelMuteAllEnabled"
        public var username: String
        public var pubkey: String

        public init(username: String, pubkey: String) {
            self.username = username
            self.pubkey = pubkey
        }
    }

    /// Channel mute-all disabled notification.
    public struct ChannelMuteAllDisabledInfo: NotificationMessageInfo {
        public static var typeName: String = "channelMuteAllDisabled"
        public var username: String
        public var pubkey: String

        public init(username: String, pubkey: String) {
            self.username = username
            self.pubkey = pubkey
        }
    }

    /// Channel dissolved notification.
    public struct ChannelDissolvedInfo: NotificationMessageInfo {
        public static var typeName: String = "channelDissolved"
        public var username: String

        public init(username: String) {
            self.username = username
        }
    }

    /// Admin info in the channel admin added notification.
    public struct ChannelAdminAddedAdminInfo: Codable {
        public var username: String
        public var pubkey: String

        public init(username: String, pubkey: String) {
            self.username = username
            self.pubkey = pubkey
        }
    }
}
