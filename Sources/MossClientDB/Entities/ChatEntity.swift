//
//  ChatEntity.swift
//  MOSS
//

import Foundation
import MossKit
import WCDBSwift

/// Chat list entity; all chat list items are stored in this table.
public final class ChatEntity: TableCodable {
    /// Chat id: the other user's pubkey for direct chats, the group id for group chats.
    public let id: String
    private var _type: Int

    /// Whether the chat is muted.
    public var isMute: Bool
    /// Whether the chat is pinned.
    public var isSticky: Bool
    /// Whether the chat is hidden.
    public var isHide: Bool
    /// Time the chat history was cleared; messages at or before this time are not shown.
    public var deletedMsgAt: Int64
    /// Recorded when entering or leaving the chat details; messages with created_at > last_readed_at are unread.
    public var lastReadedAt: Int64
    /// Unread count for channel chats, maintained by the channel message sync API.
    public var unreadCount: Int
    /// createdAt of the 39302 event.
    public var createdAt: Int64

    /// Each chat has its own draft.
    public var draftUpdateAt: Int64?
    public var draftData: Data?

    /// Whether the current chat shows the voice entry in the ChatBar.
    public var isVoiceShown: Bool = false

    /// Extension data from ChatMetadataEntity.
    public var metadata: ChatMetadataEntity?

    /// Whether all relay events have been stored in the local database.
    public var reachEnd: Bool = false

    /// Whether the chat is active: true allows it to be shown in the chat list, false does not.
    /// Takes precedence over isHide.
    public var chatting: Bool

    public enum CodingKeys: String, CodingTableKey {
        // swiftlint:disable:next nesting
        public typealias Root = ChatEntity
        public static let objectRelationalMapping = TableBinding(CodingKeys.self) {
            BindColumnConstraint(id, isPrimary: true)
            BindColumnConstraint(deletedMsgAt, defaultTo: 0)
            BindColumnConstraint(lastReadedAt, defaultTo: 0)
            BindColumnConstraint(unreadCount, defaultTo: 0)
            BindColumnConstraint(createdAt, defaultTo: 0)
            BindColumnConstraint(isMute, defaultTo: false)
            BindColumnConstraint(isSticky, defaultTo: false)
            BindColumnConstraint(isHide, defaultTo: false)
            BindColumnConstraint(reachEnd, defaultTo: false)
            BindColumnConstraint(isVoiceShown, defaultTo: false)
            BindColumnConstraint(chatting, defaultTo: true)
        }

        case id
        case _type = "type"
        case isMute = "is_mute"
        case isSticky = "is_sticky"
        case isHide = "is_hide"
        case deletedMsgAt = "deleted_msg_at"
        case lastReadedAt = "last_readed_at"
        case unreadCount = "unread_count"
        case createdAt = "created_at"
        case draftUpdateAt = "draft_update_at"
        case draftData = "draft_data"
        case isVoiceShown = "is_voice_shown"
        case reachEnd = "reach_end"
        case chatting
    }

    public init(
        id: String,
        type: ChatType,
        isMute: Bool? = nil,
        isSticky: Bool? = nil,
        isHide: Bool? = nil,
        deletedMsgAt: Int64? = nil,
        lastReadedAt: Int64? = nil,
        unreadCount: Int? = nil,
        createdAt: Int64? = nil,
        chatting: Bool? = nil
    ) {
        self.id = id
        self._type = type.rawValue
        self.createdAt = createdAt ?? Int64(Date().currentTimestamp)
        self.isMute = isMute ?? false
        self.isSticky = isSticky ?? false
        self.isHide = isHide ?? false
        self.deletedMsgAt = deletedMsgAt ?? 0
        self.lastReadedAt = lastReadedAt ?? 0
        self.unreadCount = unreadCount ?? 0
        self.chatting = chatting ?? true
    }
}

extension ChatEntity {
    /// Chat type.
    public var type: ChatType {
        ChatType(rawValue: _type) ?? .dm
    }

    /// Merges data, overwriting the current data with the data from source.
    @discardableResult
    public func assign(_ source: ChatEntity) -> ChatEntity {
        _type = source._type
        isMute = source.isMute
        isSticky = source.isSticky
        isHide = source.isHide
        deletedMsgAt = source.deletedMsgAt
        lastReadedAt = source.lastReadedAt
        unreadCount = source.unreadCount
        createdAt = source.createdAt
        draftUpdateAt = source.draftUpdateAt
        isVoiceShown = source.isVoiceShown
        metadata = source.metadata
        reachEnd = source.reachEnd

        return self
    }

}

extension ChatEntity: CustomStringConvertible {
    public var description: String {
        var result = "ChatEntity: \n"
        result += "id: \(id)\n"
        result += "type: \(type)\n"
        result += "lastReadedAt: \(lastReadedAt)\n"
        result += "createdAt: \(createdAt)\n"
        return result
    }
}
