//
//  Message.swift
//  MOSS
//

import Foundation
import MossKit
import MossNostrKit
import WCDBSwift

/// Chat message entity; all chat messages are stored in this table.
public final class MessageEntity: TableCodable {

    public let id: String
    public var pubkey: String
    public var createdAt: Int64
    public var tags: [MossNostrKit.Tag] = []
    public private(set) var _kind: Int
    public var content: String

    public var plaintext: String
    public var chatId: String

    /// Quoted event id.
    public var parentId: String?
    /// Raw value of ```MessageType```.
    public var _type: Int
    /// Message deletion time.
    public var deletedAt: Int64 = 0
    /// Raw value of ```MessageState```.
    public var _state: Int?

    /// Additional information.
    public var extra: MessageExtra?
    /// Parsed text.
    public var parsedTexts: [ParsedText] = []
    /// Time the message was inserted into the database.
    public var insertedAt: Int64? = Int64(Date().currentTimeMillis)

    /// true means this is a burn-after-read message.
    public var isBAR: Bool?
    /// Destruction time of a burn-after-read message, in seconds.
    public var burnAt: Int64? = 0
    /// Whether the message state is unsupported by the current version: true means unsupported; false or nil means supported.
    public var incompatible: Bool?

    public enum CodingKeys: String, CodingTableKey {
        // swiftlint:disable:next nesting
        public typealias Root = MessageEntity
        public static let objectRelationalMapping = TableBinding(CodingKeys.self) {
            BindColumnConstraint(id, isPrimary: true)
            BindColumnConstraint(plaintext, defaultTo: "")
            BindColumnConstraint(parsedTexts, defaultTo: "[]")
            BindColumnConstraint(deletedAt, defaultTo: 0)
            BindColumnConstraint(_state, defaultTo: MessageState.success.rawValue)
            BindColumnConstraint(insertedAt, defaultTo: 0)
            BindColumnConstraint(isBAR, defaultTo: false)
            BindColumnConstraint(burnAt, defaultTo: 0)
            BindIndex(chatId, namedWith: "_message_chat_id_index")
            BindIndex(createdAt, namedWith: "_message_created_at_index")
            BindIndex(chatId, createdAt.asIndex(orderBy: .descending), deletedAt.asIndex(orderBy: .ascending), namedWith: "_message_chat_id_created_at_deleted_at_index")
        }

        case id
        case pubkey
        case createdAt = "created_at"
        case _kind = "kind"
        case tags
        case content
        case plaintext
        case chatId = "chat_id"
        case parentId = "parent_id"
        case _type = "type"
        case deletedAt = "deleted_at"
        case _state = "state"
        case extra
        case parsedTexts = "parsed_texts"
        case insertedAt = "inserted_at"
        case isBAR = "is_disappearing"
        case burnAt = "burn_at"
        case incompatible
    }

    public init(
        id: String,
        pubkey: String,
        kind: EventKind,
        content: String = "",
        tags: [MossNostrKit.Tag] = [],
        createdAt: Int64,
        plaintext: String = "",
        chatId: String,
        parentId: String? = nil,
        type: Int,
        state: MessageState? = nil,
        extra: MessageExtra? = nil
    ) {
        self.id = id
        self.pubkey = pubkey
        self.createdAt = createdAt
        self._kind = kind.rawValue
        self.tags = tags
        self.content = content
        self.plaintext = plaintext
        self.chatId = chatId
        self.parentId = parentId
        self._type = type
        self._state = state?.rawValue
        self.extra = extra
        self.parsedTexts = parseEventContent(plaintext)
    }
}

extension MessageEntity: CustomStringConvertible {
    public var description: String {
        var result = "MessageEntity: \n"
        result += "id: \(id)\n"
        result += "pubkey: \(pubkey)\n"
        result += "createdAt: \(createdAt)\n"
        result += "kind: \(kind)\n"
        result += "chatId: \(chatId)\n"
        result += "type: \(type)"
        return result
    }
}
