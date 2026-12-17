//
//  MessageFTSEntity.swift
//  MOSS
//

import Foundation
import MossKit
import WCDBSwift
import MossNostrKit

/// Full-text search virtual table for chat messages.
public final class MessageFTSEntity: TableCodable {
    public let id: String
    public var pubkey: String
    public var createdAt: Int64
    private var _kind: Int

    public var plaintext: String
    public var chatId: String

    private var _type: Int

    public enum CodingKeys: String, CodingTableKey {
        // swiftlint:disable:next nesting
        public typealias Root = MessageFTSEntity
        public static let objectRelationalMapping = TableBinding(CodingKeys.self) {
            BindVirtualTable(
                // Set the FTS version
                withModule: .FTS5,
                // Set the tokenizer
                and: BuiltinTokenizer.Verbatim
            )
            // Exclude columns from the FTS index
            BindColumnConstraint(id, isNotIndexed: true)
            BindColumnConstraint(pubkey, isNotIndexed: true)
            BindColumnConstraint(createdAt, isNotIndexed: true)
            BindColumnConstraint(_kind, isNotIndexed: true)
            BindColumnConstraint(chatId, isNotIndexed: true)
            BindColumnConstraint(_type, isNotIndexed: true)
        }

        case id
        case pubkey
        case chatId = "chat_id"
        case plaintext
        case createdAt = "created_at"
        case _kind = "kind"
        case _type = "type"
    }

    public init(
        id: String,
        pubkey: String,
        kind: EventKind,
        createdAt: Int64,
        plaintext: String = "",
        chatId: String,
        type: MessageType
    ) {
        self.id = id
        self.pubkey = pubkey
        self.createdAt = createdAt
        self._kind = kind.rawValue
        self.plaintext = plaintext
        self.chatId = chatId
        self._type = type.rawValue
    }
}

extension MessageFTSEntity: CustomStringConvertible {
    public var description: String {
        var result = "MessageFTSEntity: \n"
        result += "id: \(id)\n"
        result += "pubkey: \(pubkey)\n"
        result += "createdAt: \(createdAt)\n"
        result += "kind: \(_kind)\n"
        result += "plaintext: \(plaintext)\n"
        result += "chatId: \(chatId)\n"
        result += "type: \(_type)\n"
        return result
    }
}
