//
//  MessageFTSOpr.swift
//  MOSS
//

import Foundation
import MossKit
import WCDBSwift

/// Full-text search operations for messages.
/// - An index must be built when inserting messages.
/// - The corresponding index must be removed when messages are deleted or recalled.
public class MessageFTSOpr: BaseOperator {
    public static let shared = MessageFTSOpr()
    public let currentTableName = DatabaseVirtualTableName.messageFTS

    public var messageOpr: MessageOpr {
        return MessageOpr.shared
    }

    public func insert(msgEntity: MessageEntity) throws {
        // The type property isn't used for this check because type falls back to .text
        guard indexable(msgEntity._type) else {
            return
        }

        let data = MessageFTSEntity(
            id: msgEntity.id,
            pubkey: msgEntity.pubkey,
            kind: msgEntity.kind,
            createdAt: msgEntity.createdAt,
            plaintext: msgEntity.plaintext,
            chatId: msgEntity.chatId,
            type: msgEntity.type
        )

        try database.run(transaction: { [weak self] _ in
            guard let self else { return }
            if self.find(id: data.id) == nil {
                // Insert.
                try database.insert(data, intoTable: currentTableName)
            }
        })
    }

    /// Searches messages in the specified chat.
    public func searchInChat(
        keyword: String,
        chatId: String,
        limit: Int = 10,
        offset: Int = 0
    ) throws -> [MessageEntity] {
        let c = DatabaseTableName.chat
        let m = DatabaseTableName.message
        let mfts = DatabaseVirtualTableName.messageFTS
        let de = DatabaseTableName.deletedEvent

        let selected: [ResultColumnConvertible] = [
            MessageEntity.Properties.id.in(table: m)
        ]

        let joinClause = Join(with: m)
        joinClause.join(mfts).on(MessageEntity.Properties.id.in(table: m) == MessageFTSEntity.Properties.id.in(table: mfts))
        joinClause.join(c).on(MessageEntity.Properties.chatId.in(table: m) == ChatEntity.Properties.id.in(table: c) && ChatEntity.Properties.id.in(table: c) == chatId)
        joinClause.leftJoin(de).on(MessageEntity.Properties.id.in(table: m) == DeletedEventEntity.Properties.id.in(table: de))

        let expr1 = MessageFTSEntity.Properties.plaintext.in(table: mfts).match("\(keyword)*")
        let expr2 = DeletedEventEntity.Properties.id.in(table: de).isNull()

        let statementSelect = StatementSelect().select(selected).from(joinClause)
        statementSelect.where(expr1 && expr2)
        statementSelect.order(by: MessageEntity.Properties.createdAt.in(table: m).order(.descending))
        statementSelect.limit(limit).offset(offset)

        let columns = try database.getColumn(from: statementSelect)
        let ids = columns.map { $0.stringValue }

        if ids.isEmpty {
            return []
        }

        // Query the corresponding messages from the msg table
        let msgs = messageOpr.findOriginal(ids: ids)

        return msgs
    }

    /// Searches messages across all chats and groups the counts.
    public func searchGroupByChat(
        keyword: String,
        limit: Int = 10,
        offset: Int = 0
    ) throws -> [(msg: MessageEntity, count: Int)] {
        let c = DatabaseTableName.chat
        let m = DatabaseTableName.message
        let mfts = DatabaseVirtualTableName.messageFTS
        let de = DatabaseTableName.deletedEvent

        let selected: [ResultColumnConvertible] = [
            MessageEntity.Properties.id.in(table: m),
            MessageEntity.Properties.id.in(table: m).count().as("count")
        ]

        let joinClause = Join(with: m)
        joinClause.join(mfts).on(MessageEntity.Properties.id.in(table: m) == MessageFTSEntity.Properties.id.in(table: mfts))
        joinClause.join(c).on(MessageEntity.Properties.chatId.in(table: m) == ChatEntity.Properties.id.in(table: c))
        joinClause.leftJoin(de).on(MessageEntity.Properties.id.in(table: m) == DeletedEventEntity.Properties.id.in(table: de))

        let expr1 = MessageFTSEntity.Properties.plaintext.in(table: mfts).match("\(keyword)*")
        let expr2 = DeletedEventEntity.Properties.id.in(table: de).isNull()

        let statementSelect = StatementSelect().select(selected).from(joinClause)
        statementSelect.where(expr1 && expr2)
        statementSelect.group(by: MessageFTSEntity.Properties.chatId.in(table: mfts))
        statementSelect.order(by: MessageEntity.Properties.createdAt.in(table: m).order(.descending))
        statementSelect.limit(limit).offset(offset)

        let rows = try database.getRows(from: statementSelect)
        let ids = rows.map { row in
            return row[0].stringValue
        }

        if ids.isEmpty {
            return []
        }
        // Query the corresponding messages from the msg table
        let msgs = messageOpr.findOriginal(ids: ids)

        var result: [(msg: MessageEntity, count: Int)] = []
        for row in rows {
            let id = row[0].stringValue
            let count = row[1].intValue
            if let msg = msgs.first(where: { $0.id == id }) {
                result.append((msg: msg, count: count))
            }
        }
        return result
    }

    /// Deletes message indexes before deletedMsgAt.
    public func delete(chatId: String, deletedMsgAt: Int64) throws {
        try database.delete(
            fromTable: currentTableName,
            where: MessageFTSEntity.Properties.chatId == chatId && MessageFTSEntity.Properties.createdAt <= deletedMsgAt
        )
    }
    public func delete(id: String) throws {
        try database.delete(
            fromTable: currentTableName,
            where: MessageFTSEntity.Properties.id == id
        )
    }

    public func delete(ids: [String]) throws {
        let expr = MessageFTSEntity.Properties.id.in(ids)
        try database.delete(fromTable: currentTableName, where: expr)
    }

    /// Returns whether the message needs to be indexed.
    private func indexable(_ type: Int) -> Bool {
        switch type {
        case MessageType.text.rawValue, MessageType.greeting.rawValue, MessageType.startChat.rawValue:
            return true
        default:
            return false
        }
    }

    private func find(id: String) -> MessageFTSEntity? {
        let data: MessageFTSEntity? = try? database.getObject(fromTable: currentTableName, where: MessageFTSEntity.Properties.id == id)
        return data
    }
}
