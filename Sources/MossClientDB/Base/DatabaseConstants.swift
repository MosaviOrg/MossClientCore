//
//  DatabaseConstants.swift
//  MOSS
//

import Foundation
import MossClientCore
import MossKit

/// Keeps the original Database logging entry point; the SDK environment forwards it to the logger injected by the App.
public func DBILog(_ str: String) {
    MSLogger.info("🗄️🗄️🗄️ \(str)", category: .database)
}

public func DBELog(_ str: String) {
    MSLogger.error("🗄️🗄️🗄️ \(str)", category: .database)
}

public func DBDLog(_ str: String) {
    MSLogger.debug("🗄️🗄️🗄️ \(str)", category: .database)
}

public enum DatabaseTableName {
    public static let userMetadata = "userMetadata"
    public static let contact = "contact"
    public static let settings = "settings"
    public static let contactRelationship = "contactRelationship"
    public static let message = "message"
    public static let chat = "chat"
    public static let createdAtVerifier = "createdAtVerifier"
    public static let messageHistoryRecord = "messageHistoryRecord"
    public static let deletedEvent = "deletedEvent"
    public static let pendingRecall = "pendingRecall"
    public static let groupMetadata = "groupMetadata"
    public static let groupMember = "groupMember"
    public static let channelMetadata = "channelMetadata"
    public static let channelMember = "channelMember"
    public static let groupKey = "groupKey"
    public static let groupApply = "groupApply"
    public static let giftWrapRecord = "giftWrapRecord"
    public static let serverMetadata = "serverMetadata"
    public static let chatMetadata = "chatMetadata"
    public static let tasks = "tasks"
    public static let squarePost = "squarePost"
    public static let userPost = "userPost"
    public static let localPost = "localPost"
    public static let postReply = "postReply"
    public static let momentsPrivacy = "momentsPrivacy"
    public static let postLikes = "postLikes"
    public static let momentsInteraction = "momentsInteraction"
}

/// Virtual table names, used for full-text search.
public enum DatabaseVirtualTableName {
    public static let messageFTS = "messageFTS"
    public static let userNameFTS = "userNameFTS"
    public static let groupMemberFTS = "groupMemberFTS"
    public static let groupNameFTS = "groupNameFTS"
    public static let channelNameFTS = "channelNameFTS"
    public static let serverNameFTS = "serverNameFTS"
}

public struct UserRelationshipValue: OptionSet {
    public let rawValue: Int

    public init(rawValue: Int) {
        self.rawValue = rawValue
    }

    /// I blocked the other user.
    public static let blockedFromMe = UserRelationshipValue(rawValue: 1 << 0)
    /// I deleted the other user.
    public static let deletedFromMe = UserRelationshipValue(rawValue: 1 << 1)
    /// The other user blocked me.
    public static let blockedFromOther = UserRelationshipValue(rawValue: 1 << 2)
    /// The other user deleted me.
    public static let deletedFromOther = UserRelationshipValue(rawValue: 1 << 3)
    /// Stranger.
    public static let stranger = UserRelationshipValue(rawValue: 1 << 4)
    /// Mutual friends.
    public static let friend = UserRelationshipValue(rawValue: 1 << 5)
    /// In my friend list.
    public static let inMyContact = UserRelationshipValue(rawValue: 1 << 6)
    /// In the other user's friend list.
    public static let inOthersContact = UserRelationshipValue(rawValue: 1 << 7)
}

public enum ApplicationTypeName: String {
    case moss
    case nostr
}

public enum MessageType: Int {
    case text = 1
    case image = 2
    case video = 3
    case contactCard = 4
    case groupCard = 5
    /// Voice message.
    case voice = 6
    /// Audio/video call.
    case call = 7
    case emoji = 8
    /// Recalled message.
    case recall = 9
    case notification = 10
    /// File message.
    case file = 11
    /// Group call.
    case groupCall = 12
    // Raw values 13-17 are reserved and must not be reused. Stored messages
    // with these values decode as `unsupported`.
    /// Channel card.
    case channelCard = 18

    // The following types are not used in event tags.

    /// Greeting message.
    case greeting = 101
    /// Hint shown above greeting messages.
    case greetingHint = 102
    /// Became friends and started chatting; I am the side whose request was approved.
    case startChat = 103
    /// Blocked hint.
    case blockedHint = 104
    /// Deleted hint.
    case deletedHint = 105
    /// Start-chatting hint; I am the side that approved the request.
    case startChatHint = 106
    /// Hint message for enabling or disabling burn-after-read.
    case disappearing = 107

    // The following types are message types returned by server APIs.

    /// Service account text message.
    case serverText = 20

    /// Placeholder for stored raw values that this version does not recognize,
    /// including the reserved values 13-17. It is never sent in event tags.
    case unsupported = -1
}

public enum MessageState: Int {
    case pending = 1
    case failed = 2
    case success = 3
}

public enum ChatType: Int, Codable {
    /// Direct chat.
    case dm = 1
    /// Group chat.
    case group = 2
    /// Channel.
    case channel = 12
    /// Team account.
    case team = 3

    public var desc: String {
        switch self {
        case .dm:
            return "dm"
        case .group:
            return "group"
        case .channel:
            return "channel"
        case .team:
            return "team"
        }
    }
}

public enum DatabaseOprError: LocalizedError {
    /// The other user's public key was not found.
    case notFoundCounterpartPubkey
    /// The chat ID was not found.
    case notFoundChatId
    /// The database instance is nil.
    case databaseIsNil
    /// The public key is empty.
    case pubkeyIsNil
    /// The message was not found.
    case notFoundMessage
    /// The event does not belong to the current user.
    case notMyEvent
    /// The entity was not found.
    case entityNotFound

    public var errorDescription: String? {
        switch self {
        case .notFoundCounterpartPubkey:
            return "Counterpart pubkey not found"
        case .notFoundChatId:
            return "Chat ID not found"
        case .databaseIsNil:
            return "Database instance is nil"
        case .pubkeyIsNil:
            return "Pubkey is nil"
        case .notFoundMessage:
            return "Message not found"
        case .notMyEvent:
            return "Event does not belong to current user"
        case .entityNotFound:
            return "Entity not found"
        }
    }
}

/// Server-assigned ServerMetadataEntity.type values; kept in sync with the server database.
public enum ServerMetadataType: Int {
    /// Team account.
    case team = 1
}
