//
//  DeletedEventOpr.swift
//  MOSS
//

import Foundation
import MossKit
import MossNostrKit
import WCDBSwift

/// Deleted event table operations.
public class DeletedEventOpr: BaseOperator {
    public static let shared = DeletedEventOpr()
    public let currentTableName = DatabaseTableName.deletedEvent

    /// Message recall.
    /// - Parameters:
    ///   - deleterPubkey: The signer of the kind 5 deletion event; nil for a recall made on this device.
    ///   - replaceExisting: Pass true once the deleter is known to be allowed to recall the message,
    ///     so that an earlier unconfirmed record is overwritten.
    public func insert(
        chatId: String,
        id: String,
        createdAt: Int64?,
        deleterPubkey: String? = nil,
        replaceExisting: Bool = false
    ) throws {
        let object = DeletedEventEntity(id: id, chatId: chatId, createdAt: createdAt, deleterPubkey: deleterPubkey)
        if replaceExisting {
            try database.insertOrReplace(object, intoTable: currentTableName)
        } else {
            try database.insertOrIgnore(object, intoTable: currentTableName)
        }

        let userInfo = ["is_recall": true]
        // Notify the chat detail page to recall the message
        NotificationCenter.default.post(name: .MessageDidUpdated, object: id, userInfo: userInfo)
        // Notify the chat list to re-render the cell
        NotificationCenter.default.post(name: .ChatDidUpserted, object: chatId)
    }

    // MARK: - Recall authorization (#2620)

    /// Returns whether `deleterPubkey` may recall the given message.
    /// Group recalls are signed with the one-time key of the message's gift wrap,
    /// so the gift wrap pubkey of the message is accepted as well.
    public func isAuthorizedRecall(deleterPubkey: String?, messageId: String, messageAuthor: String) -> Bool {
        if RecallAuthorization.isAuthorized(deleterPubkey: deleterPubkey, messageAuthor: messageAuthor) {
            return true
        }
        return RecallAuthorization.isAuthorized(
            deleterPubkey: deleterPubkey,
            messageAuthor: messageAuthor,
            wrapperPubkeys: wrapperPubkeys(rumorId: messageId)
        )
    }

    /// Removes a record written before the message arrived (by an earlier version, before
    /// pending recalls were kept separately) when its deleter may not recall the message,
    /// so the message is not shown as recalled and queries that join this table by id
    /// (chat list, search) stay consistent.
    public func discardUnauthorizedRecall(messageId: String, messageAuthor: String) {
        guard let record: DeletedEventEntity = try? database.getObject(
            fromTable: currentTableName,
            where: DeletedEventEntity.Properties.id == messageId
        ) else {
            return
        }
        guard !isAuthorizedRecall(
            deleterPubkey: record.deleterPubkey,
            messageId: messageId,
            messageAuthor: messageAuthor
        ) else {
            return
        }
        try? database.delete(
            fromTable: currentTableName,
            where: DeletedEventEntity.Properties.id == messageId
        )
    }

    // MARK: - Recalls that arrive before the message

    /// Keeps a recall whose message has not arrived yet. One row per (message id, deleter),
    /// so a forged recall that arrives first cannot hide the sender's real one.
    public func insertPending(chatId: String, id: String, createdAt: Int64?, deleterPubkey: String) throws {
        let object = PendingRecallEntity(id: id, deleterPubkey: deleterPubkey, chatId: chatId, createdAt: createdAt)
        try database.insertOrIgnore(object, intoTable: DatabaseTableName.pendingRecall)
    }

    /// Call after a message is stored. Applies a pending recall from someone allowed to recall
    /// the message, removes the other pending recalls for it, and drops an unauthorized record
    /// written by an earlier version.
    public func resolvePendingRecalls(messageId: String, messageAuthor: String) {
        discardUnauthorizedRecall(messageId: messageId, messageAuthor: messageAuthor)

        let pendingTable = DatabaseTableName.pendingRecall
        let pending: [PendingRecallEntity] = (try? database.getObjects(
            fromTable: pendingTable,
            where: PendingRecallEntity.Properties.id == messageId
        )) ?? []
        guard !pending.isEmpty else {
            return
        }
        try? database.delete(fromTable: pendingTable, where: PendingRecallEntity.Properties.id == messageId)

        let authorized = pending
            .filter {
                isAuthorizedRecall(deleterPubkey: $0.deleterPubkey, messageId: messageId, messageAuthor: messageAuthor)
            }
            .min { ($0.createdAt ?? 0) < ($1.createdAt ?? 0) }
        guard let authorized else {
            return
        }
        try? insert(
            chatId: authorized.chatId ?? "",
            id: messageId,
            createdAt: authorized.createdAt,
            deleterPubkey: authorized.deleterPubkey,
            replaceExisting: true
        )
    }

    private func wrapperPubkeys(rumorId: String) -> [String] {
        guard let record = GiftWrapRecordOpr.shared.find(rumorId: rumorId) else {
            return []
        }
        var pubkeys: [String] = []
        if let pubkey = record.wrapperPubkey, !pubkey.isEmpty {
            pubkeys.append(pubkey)
        }
        // Group messages sent from this device only keep the one-time private key.
        if !record.wrapperPrivateKey.isEmpty,
           let keyPair = KeyPair(privateKeyHex: record.wrapperPrivateKey) {
            pubkeys.append(keyPair.publicKeyHex)
        }
        return pubkeys
    }

    /// Checks whether the given id exists in the table and returns it if so.
    public func find(id: String) -> String? {
        let results = find(ids: [id])
        return results.first
    }

    /// Checks whether the given id exists in the table and returns it if so.
    public func find(ids: [String]) -> [String] {
        let expr1 = DeletedEventEntity.Properties.id.in(ids)

        let statementSelect = StatementSelect().select(DeletedEventEntity.Properties.id)
        statementSelect.from(currentTableName)
        statementSelect.where(expr1)

        if let data = try? database.getColumn(from: statementSelect) {
            let result: [String] = data.map { $0.stringValue }
            return result
        }
        return []
    }
}
