//
//  PendingRecallEntity.swift
//  MossClientDB
//

import Foundation
import MossKit
import WCDBSwift

/// A recall (kind 5) that arrived before the message it names.
///
/// Every signer is kept, keyed by (message id, deleter), so that a forged recall arriving first
/// cannot hide the sender's real one. When the message arrives, only a recall from someone allowed
/// to recall it is applied (DeletedEventOpr.resolvePendingRecalls) and the rows are removed.
public final class PendingRecallEntity: TableCodable {
    /// Id named by the recall.
    public let id: String
    /// Signer of the kind 5.
    public let deleterPubkey: String
    public var chatId: String?
    public var createdAt: Int64?

    public enum CodingKeys: String, CodingTableKey {
        // swiftlint:disable:next nesting
        public typealias Root = PendingRecallEntity
        public static let objectRelationalMapping = TableBinding(CodingKeys.self) {
            BindMultiPrimary(id, deleterPubkey)
        }

        case id
        case deleterPubkey = "deleter_pubkey"
        case chatId = "chat_id"
        case createdAt = "created_at"
    }

    public init(id: String, deleterPubkey: String, chatId: String?, createdAt: Int64?) {
        self.id = id
        self.deleterPubkey = deleterPubkey
        self.chatId = chatId
        self.createdAt = createdAt
    }
}
