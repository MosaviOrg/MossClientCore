//
//  MessageOpr.swift
//  MOSS
//

import Foundation
import MossKit
import MossNostrKit
import WCDBSwift

/// Message table operations.
public class MessageOpr: BaseOperator {
    public static let shared = MessageOpr()
    public let currentTableName = DatabaseTableName.message

    public var messageFTSOpr: MessageFTSOpr {
        return MessageFTSOpr.shared
    }

    // MARK: - Delete

    /// Deletes a message; mainly used to delete temporary messages.
    public func delete(id: String, tempMsg: Bool = false) {
        if tempMsg {
            // Delete the temporary message.
            try? database.delete(fromTable: currentTableName, where: MessageEntity.Properties.id == id)
        } else {
            // Delete the message by setting deletedAt to the current timestamp,
            // and clear the message content fields.
            let expr = MessageEntity.Properties.id == id
            let rowsData: [ColumnEncodable] = [
                Int64(Date().currentTimestamp),
                "",
                "",
                [ParsedText]()
            ]
            let rows = [
                MessageEntity.Properties.deletedAt,
                MessageEntity.Properties.content,
                MessageEntity.Properties.plaintext,
                MessageEntity.Properties.parsedTexts
            ]
            try? database.update(table: currentTableName, on: rows, with: rowsData, where: expr)
        }
        // Delete the indexed message.
        try? messageFTSOpr.delete(id: id)
        NotificationCenter.default.post(name: .MessageDidDeleted, object: id)
    }

    /// Soft-deletes messages in batch and deletes their indexed messages.
    public func delete(ids: [String], chatId: String? = nil, isNotify: Bool = false) {
        guard !ids.isEmpty else {
            return
        }

        let expr = MessageEntity.Properties.id.in(ids)
        let rowsData: [ColumnEncodable] = [
            Int64(Date().currentTimestamp),
            "",
            "",
            [ParsedText]()
        ]
        let rows = [
            MessageEntity.Properties.deletedAt,
            MessageEntity.Properties.content,
            MessageEntity.Properties.plaintext,
            MessageEntity.Properties.parsedTexts
        ]
        try? database.update(table: currentTableName, on: rows, with: rowsData, where: expr)
        // Delete the indexed messages.
        try? messageFTSOpr.delete(ids: ids)

        if isNotify {
            // Server-side deletion must also refresh the message list and the chat list.
            ids.forEach { id in
                NotificationCenter.default.post(name: .MessageDidDeleted, object: id)
            }
            NotificationCenter.default.post(name: .ChatDidUpserted, object: chatId)
        }
    }

    // MARK: - Update

    /// Updates the message status.
    public func updateState(id: String, chatId: String? = nil, state: MessageState) throws {
        let expr = MessageEntity.Properties.id == id
        let row: [ColumnEncodable] = [state.rawValue]
        try database.update(table: currentTableName, on: [MessageEntity.Properties._state], with: row, where: expr)
        NotificationCenter.default.post(name: .MessageDidUpdated, object: id)
        // Refresh the chat list as well.
        if let chatId {
            NotificationCenter.default.post(name: .ChatDidUpserted, object: chatId)
        }
    }

    /// Updates the message extra.
    public func updateExtra(id: String, extra: MessageExtra?, needNotification: Bool = false) throws {
        let expr = MessageEntity.Properties.id == id
        var rows: [ColumnEncodable] = []
        if let extra {
            rows.append(extra)
        }
        try database.update(table: currentTableName, on: [MessageEntity.Properties.extra], with: rows, where: expr)
        if needNotification {
            NotificationCenter.default.post(name: .MessageDidUpdated, object: id)
        }
    }

    /// Updates the message tags, mainly for dim; this data is non-essential, so no notification is sent.
    public func updateTags(id: String, tags: [MossNostrKit.Tag]) throws {
        let expr = MessageEntity.Properties.id == id
        let rows: [ColumnEncodable] = [tags]
        try database.update(table: currentTableName, on: [MessageEntity.Properties.tags], with: rows, where: expr)
    }

    /// Updates the message plaintext and parsedTexts.
    /// Used after a successful upload to replace the temporary message's plaintext with the URL.
    /// No notification is sent.
    public func updatePlaintext(id: String, plaintext: String) throws {
        let expr = MessageEntity.Properties.id == id
        let parsedTexts = parseEventContent(plaintext)

        try database.update(
            table: currentTableName,
            on: [MessageEntity.Properties.plaintext, MessageEntity.Properties.parsedTexts],
            with: [plaintext, parsedTexts],
            where: expr
        )
    }

    /// Updates the message createdAt.
    /// Called only when a DeletionEvent is received before a message with the same id.
    public func updateCreatedAt(id: String, createdAt: Int64) throws {
        let expr = MessageEntity.Properties.id == id
        let rows: [ColumnEncodable] = [createdAt]
        try database.update(table: currentTableName, on: [MessageEntity.Properties.createdAt], with: rows, where: expr)
    }

    /// Marks a voice message as played.
    public func updateAudioToPlayed(id: String, chatId: String) throws {
        guard let data = findOrignalMsg(id: id) else {
            return
        }
        var extra: MessageExtra
        if let ext = data.extra {
            extra = ext
            extra.isPlayed = true
        } else {
            extra = MessageExtra(
                isPlayed: true
            )
        }

        try updateExtra(id: id, extra: extra)
        // Refresh the chat list as well.
        NotificationCenter.default.post(name: .ChatDidUpserted, object: chatId)
    }

    /// Updates the message burnAt time; Message must be refreshed here to support multi-device sync.
    public func updateBurnAt(id: String, burnAt: Int64) throws {
        let expr = MessageEntity.Properties.id == id
        let rows: [ColumnEncodable] = [burnAt]
        try database.update(table: currentTableName, on: [MessageEntity.Properties.burnAt], with: rows, where: expr)
        NotificationCenter.default.post(name: .MessageDidUpdated, object: id)
    }

    // MARK: - Recall
    /// Recalls a message by inserting a record into deletedEventOpr.
    public func recall(id: String, chatId: String) throws {
        try database.run(transaction: { [weak self] _ in
            guard let self else { return }
            let currentTime = Int64(Date().currentTimestamp)

            // If the message has reeditData, update recalledAt to allow re-editing.
            if let entity = findOrignalMsg(id: id), entity.extra?.reeditData != nil {
                var extra = entity.extra ?? MessageExtra()
                extra.recalledAt = currentTime
                try? updateExtra(id: id, extra: extra, needNotification: false)
            }

            let deletedEventOpr = DeletedEventOpr.shared
            try deletedEventOpr.insert(chatId: chatId, id: id, createdAt: currentTime)
        })
    }
}
