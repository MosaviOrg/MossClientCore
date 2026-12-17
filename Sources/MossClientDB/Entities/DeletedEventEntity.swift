//
//  DeletedEventEntity.swift
//  MOSS
//

import Foundation
import MossKit
import WCDBSwift

/// Stores the e tags from kind 5 deletion events.
public final class DeletedEventEntity: TableCodable {
    // Event ID.
    public let id: String

    public var chatId: String?
    public var createdAt: Int64?
    /// The signer of the kind 5 deletion event.
    /// Empty for recalls made on this device and for records written by earlier versions.
    public var deleterPubkey: String?

    public enum CodingKeys: String, CodingTableKey {
        // swiftlint:disable:next nesting
        public typealias Root = DeletedEventEntity
        public static let objectRelationalMapping = TableBinding(CodingKeys.self) {
            BindColumnConstraint(id, isPrimary: true)
        }

        case id
        case chatId = "chat_id"
        case createdAt = "created_at"
        case deleterPubkey = "deleter_pubkey"
    }

    public init(id: String, chatId: String?, createdAt: Int64? = nil, deleterPubkey: String? = nil) {
        self.id = id
        self.chatId = chatId
        self.createdAt = createdAt
        self.deleterPubkey = deleterPubkey
    }
}

extension DeletedEventEntity: CustomStringConvertible {
    public var description: String {
        var result = "DeletedEventEntity: \n"
        result += "id: \(id)\n"
        result += "chatId: \(chatId ?? "nil")\n"
        result += "createdAt: \(createdAt ?? 0)\n"
        result += "deleterPubkey: \(deleterPubkey ?? "nil")\n"
        return result
    }
}
