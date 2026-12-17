//
//  MessageOpr+Find.swift
//  MOSS
//

import Foundation
import MossKit
import WCDBSwift

// MARK: - Find
extension MessageOpr {
    // MARK: - Ordering

    /// Message ordering: createdAt descending; when createdAt is equal, insertedAt descending.
    public var orderByCreatedAtDesc: [OrderBy] {
        return [
            MessageEntity.Properties.createdAt.in(table: currentTableName).order(.descending),
            MessageEntity.Properties.insertedAt.in(table: currentTableName).order(.descending)
        ]
    }

    /// Message ordering: createdAt ascending; when createdAt is equal, insertedAt ascending.
    public var orderByCreatedAtAsc: [OrderBy] {
        return [
            MessageEntity.Properties.createdAt.in(table: currentTableName).order(.ascending),
            MessageEntity.Properties.insertedAt.in(table: currentTableName).order(.ascending)
        ]
    }

    // MARK: - Messages

    /// Finds the specified message.
    public func find(id: String) -> MessageEntity? {

        // Check deletedEventOpr to see whether this is a recalled message.
        let deletedEventOpr = DeletedEventOpr.shared
        let recalledId = deletedEventOpr.find(id: id)

        let entity: MessageEntity? = try? database.getObject(
            fromTable: currentTableName,
            where: MessageEntity.Properties.id == id
        )
        if recalledId != nil {
            entity?.type = .recall
        }
        return entity
    }

    /// Finds the specified messages and returns multiple results; recalled messages are not filtered.
    public func findOriginal(ids: [String]) -> [MessageEntity] {
        let data: [MessageEntity]? = try? database.getObjects(
            fromTable: currentTableName,
            where: MessageEntity.Properties.id.in(ids),
            orderBy: orderByCreatedAtDesc
        )
        return data ?? []
    }

    /// Finds the original message; does not query recalled messages.
    public func findOrignalMsg(id: String) -> MessageEntity? {
        let entity: MessageEntity? = try? database.getObject(
            fromTable: currentTableName,
            where: MessageEntity.Properties.id == id
        )
        return entity
    }

    /// Finds messages that are incompatible with the current version.
    public func findIncompatibleMessages(since: Int64?) -> [MessageEntity] {
        var expr = MessageEntity.Properties.incompatible == true && MessageEntity.Properties.deletedAt == 0
        if let since {
            let exprSince = MessageEntity.Properties.createdAt >= since
            expr = expr && exprSince
        }
        let data: [MessageEntity]? = try? database.getObjects(
            fromTable: currentTableName,
            where: expr,
            orderBy: orderByCreatedAtAsc
        )
        return data ?? []
    }

    // MARK: - List

    /// List query: returns up to `limit` messages with createdAt less than or equal to until, sorted by createdAt descending.
    /// - Parameters:
    ///  - until: In seconds, a 10-digit timestamp.
    ///  - deletedMsgAt: The time the chat was deleted.
    public func listWith(
        chatId: String,
        limit: Int = 20,
        until: Int64?,
        deletedMsgAt: Int64 = 0
    ) -> [MessageEntity] {
        guard until ?? Int64(Date().currentTimestamp) > deletedMsgAt else {
            return []
        }

        // Messages for the specified chatId.
        let exprChatId = MessageEntity.Properties.chatId == chatId

        // Message time must be greater than deletedMsgAt.
        let exprDeletedAt = MessageEntity.Properties.createdAt > deletedMsgAt
        // Exclude greeting, greetingHint, and startChat messages.
        let expr1 = MessageEntity.Properties._type != MessageType.greeting.rawValue
        let expr2 = MessageEntity.Properties._type != MessageType.greetingHint.rawValue
        let expr3 = MessageEntity.Properties._type != MessageType.startChat.rawValue
        let expr4 = MessageEntity.Properties._type != MessageType.startChatHint.rawValue

        var expr = exprChatId && exprDeletedAt && expr1 && expr2 && expr3 && expr4
        if let until {
            // Messages earlier than until.
            let exprCreatedAt = MessageEntity.Properties.createdAt <= until
            expr = exprCreatedAt && expr
        }

        let data: [MessageEntity]? = try? _listWith(expression: expr, orderBy: orderByCreatedAtDesc, limit: limit)
        // data is sorted by createdAt descending.
        return data ?? []

    }

    /// List query: returns up to `limit` messages with createdAt greater than or equal to since, sorted by createdAt ascending.
    /// - Parameters:
    ///  - since: In seconds, a 10-digit timestamp.
    public func listWith(
        chatId: String,
        limit: Int = 20,
        since: Int64,
        deletedMsgAt: Int64 = 0
    ) -> [MessageEntity] {
        // Messages later than since.
        // Message time must be greater than deletedMsgAt.
        let since = max(since, deletedMsgAt, 1)
        let exprCreatedAt = MessageEntity.Properties.createdAt >= since
        // Messages for the specified chatId.
        let exprChatId = MessageEntity.Properties.chatId == chatId

        // When fetching messages top-down, there is no need to exclude greeting, greetingHint, and startChat messages.

        let expr = exprChatId && exprCreatedAt

        let data: [MessageEntity]? = try? _listWith(expression: expr, orderBy: orderByCreatedAtAsc, limit: limit)
        return data ?? []
    }

    /// Finds all messages within the specified second, sorted by creation time and then insertion time, descending.
    /// - Parameters:
    ///   - chatId: The chat ID.
    ///   - createdAt: Message creation time, in seconds.
    ///   - deletedMsgAt: The time the chat was deleted.
    public func listWithSameCreatedAt(
        chatId: String,
        createdAt: Int64,
        deletedMsgAt: Int64 = 0
    ) -> [MessageEntity] {
        guard createdAt > deletedMsgAt else {
            return []
        }

        // Find messages in the specified chat with the same creation time.
        let exprChatId = MessageEntity.Properties.chatId == chatId
        let exprCreatedAt = MessageEntity.Properties.createdAt == createdAt
        // Consistent with paged queries: filter out deleted and expired burn-after-reading messages.
        let now = Int64(Date().currentTimestamp)
        let exprDeletedAt = MessageEntity.Properties.deletedAt == 0
        let exprBurnAt = MessageEntity.Properties.burnAt == 0 || MessageEntity.Properties.burnAt > now
        let expression = exprChatId && exprCreatedAt && exprDeletedAt && exprBurnAt

        let data: [MessageEntity]? = try? database.getObjects(
            fromTable: currentTableName,
            where: expression,
            orderBy: orderByCreatedAtDesc
        )
        guard let data else {
            return []
        }

        // Convert recalled messages to the recalled message type.
        let ids = data.map { $0.id }
        let recalledIds = DeletedEventOpr.shared.find(ids: ids)
        if !recalledIds.isEmpty {
            for message in data where recalledIds.contains(message.id) {
                message.type = .recall
            }
        }
        return data
    }

    /// List query: returns up to `limit` messages with createdAt less than or equal to until, sorted by createdAt descending.
    /// Queries only certain special messages; currently only private chats have special messages.
    public func listSpecialWith(
        chatId: String,
        limit: Int = 20,
        until: Int64,
        deletedMsgAt: Int64 = 0
    ) -> [MessageEntity] {
        guard until > deletedMsgAt else {
            return []
        }
        // Messages earlier than until.
        let exprCreatedAt = MessageEntity.Properties.createdAt <= until
        // Messages for the specified chatId.
        let exprChatId = MessageEntity.Properties.chatId == chatId
        // Message time must be greater than deletedMsgAt.
        let exprDeletedAt = MessageEntity.Properties.createdAt > deletedMsgAt

        let expr1 = MessageEntity.Properties._type == MessageType.greeting.rawValue
        let expr2 = MessageEntity.Properties._type == MessageType.greetingHint.rawValue
        let expr3 = MessageEntity.Properties._type == MessageType.startChat.rawValue
        let expr4 = MessageEntity.Properties._type == MessageType.startChatHint.rawValue

        let expr = exprCreatedAt && exprChatId && exprDeletedAt && (expr1 || expr2 || expr3 || expr4)

        let data: [MessageEntity]? = try? _listWith(expression: expr, orderBy: orderByCreatedAtDesc, limit: limit)
        return data ?? []
    }

    // MARK: - Unread

    /// Returns the unread message count of a chat, and whether any message @mentions me.
    /// If any unread message @mentions me, mention is true.
    public func getUnreadInfo(chatId: String, lastReadedAt: Int64, deletedMsgAt: Int64) -> (unreadNumber: Int, mention: Bool) {
        let mtab = DatabaseTableName.message
        let dtab = DatabaseTableName.deletedEvent
        // Unread messages must be later than both the last read time and the clear-history time.
        let unreadSince = max(lastReadedAt, deletedMsgAt)
        let expr2 = MessageEntity.Properties.createdAt.in(table: mtab) > unreadSince
        // Messages for the specified chatId.
        let expr3 = MessageEntity.Properties.chatId.in(table: mtab) == chatId
        // The message must not be deleted.
        let expr4 = MessageEntity.Properties.deletedAt.in(table: mtab) == 0
        // Not sent by myself.
        let expr5 = MessageEntity.Properties.pubkey != myPubkey

        // Join condition: m.id == d.id.
        let expr6 = MessageEntity.Properties.id.in(table: mtab) == DeletedEventEntity.Properties.id.in(table: dtab)
        let subQuery = StatementSelect().select(1).from(dtab).where(expr6)
        // Message id is not in deletedEvent.
        let exprRecall = Expression.notExists(subQuery)

        do {
            let select: Select = try database.prepareSelect(
                on: MessageEntity.Properties.all,
                fromTable: currentTableName
            ).where(expr2 && expr3 && expr4 && expr5 && exprRecall)

            let objects: [MessageEntity] = try select.allObjects()
            var mention = false

            // Iterate over objects to check for @all or @me messages.
            if objects.first(where: { $0.isMentioned(myPubkey) }) != nil {
                mention = true
            }

            // Group voice call messages do not count as unread.
            let withoutGroupCall = objects.filter { object in
                return object.type != .groupCall
            }
            let unreadNumber = withoutGroupCall.count

            return (unreadNumber, mention)
        } catch {
            return (0, false)
        }
    }

    // MARK: - Status

    /// Returns all of the current user's messages in pending status.
    public func getAllPendingMsg() -> [MessageEntity] {
        // XXX: Add a time limit to avoid a full table scan.
        let expr1 = MessageEntity.Properties.pubkey == myPubkey
        let expr2 = MessageEntity.Properties._state == MessageState.pending.rawValue
        let data: [MessageEntity]? = try? _listWith(expression: expr1 && expr2, orderBy: [MessageEntity.Properties.createdAt.order(.descending)])
        return data ?? []
    }

    // MARK: - Chat Boundaries

    /// Returns the last message of a chat (excluding messages deleted by the user).
    public func getUndeletedLastMsg(chatId: String) -> MessageEntity? {
        let now = Int64(Date().currentTimestamp)
        let tmsg = currentTableName
        let tchat = DatabaseTableName.chat

        let msgEntityProps = MessageEntity.Properties.all.map {
            $0.in(table: tmsg)
        }

        let expr1 = MessageEntity.Properties.chatId.in(table: tmsg) == chatId
        // The message must not be deleted.
        let expr2 = MessageEntity.Properties.deletedAt.in(table: tmsg) == 0

        // chatId == chat id
        let expr5 = MessageEntity.Properties.chatId.in(table: tmsg) == ChatEntity.Properties.id.in(table: tchat)
        // Condition: createdAt > deletedMsgAt.
        let expr6 = MessageEntity.Properties.createdAt.in(table: tmsg) > ChatEntity.Properties.deletedMsgAt.in(table: tchat)
        // The message must not be expired.
        let expr7 = MessageEntity.Properties.burnAt.in(table: tmsg) == 0 || MessageEntity.Properties.burnAt.in(table: tmsg) > now

        let multiSelect = try? database.prepareMultiSelect(
            on: msgEntityProps,
            fromTables: [DatabaseTableName.message, DatabaseTableName.chat]
        ).where(expr1 && expr2 && expr5 && expr6 && expr7).limit(1).order(by: orderByCreatedAtDesc)

        if let data = try? multiSelect?.allMultiObjects(), let item = data.first {
            let msg: MessageEntity? = item[tmsg] as? MessageEntity
            if let msg {
                // Check whether this message has been recalled.
                // If so, set the message type to recalled.
                let deletedEventOpr = DeletedEventOpr.shared
                if deletedEventOpr.find(id: msg.id) != nil {
                    msg.type = .recall
                }
                return msg
            }
        }
        return nil
    }

    /// Returns the last message sent to me.
    public func getLastReceivedMsg(chatId: String) -> MessageEntity? {
        let expr1 = MessageEntity.Properties.chatId == chatId
        // The message must not be deleted.
        let expr2 = MessageEntity.Properties.deletedAt == 0
        // Not sent by myself.
        let expr3 = MessageEntity.Properties.pubkey != myPubkey

        let data: MessageEntity? = try? database.getObject(
            fromTable: currentTableName,
            where: expr1 && expr2 && expr3,
            orderBy: orderByCreatedAtDesc
        )
        return data
    }

    /// Returns the first message of a chat, even if it has been deleted.
    public func getFirstMsg(chatId: String) -> MessageEntity? {
        let expr1 = MessageEntity.Properties.chatId == chatId

        let data: MessageEntity? = try? database.getObject(
            fromTable: currentTableName,
            where: expr1,
            orderBy: orderByCreatedAtAsc
        )
        return data
    }

    /// Returns the last message of a chat, even if it has been deleted.
    public func getLastMsg(chatId: String) -> MessageEntity? {
        let expr1 = MessageEntity.Properties.chatId == chatId

        let data: MessageEntity? = try? database.getObject(
            fromTable: currentTableName,
            where: expr1,
            orderBy: orderByCreatedAtDesc
        )
        return data
    }

    // MARK: - Burn After Reading

    /// Finds expired, undeleted messages, limited to 100.
    public func findExpiredBARMessages() -> [MessageEntity] {
        let now = Int64(Date().currentTimestamp)
        // Undeleted messages.
        let exprDeletedAt = MessageEntity.Properties.deletedAt == 0
        // Expired messages.
        let exprBurnAt = MessageEntity.Properties.burnAt > 0 && MessageEntity.Properties.burnAt <= now
        let data: [MessageEntity]? = try? database.getObjects(
            fromTable: currentTableName,
            where: exprDeletedAt && exprBurnAt,
            orderBy: orderByCreatedAtDesc,
            limit: 100  // Limit to 100 expired messages
        )
        return data ?? []
    }

    /// Finds unread burn-after-reading messages from n days ago, limited to 100.
    public func findStaleUnreadBARMessages(olderThanSeconds: Int = 2_592_000) -> [MessageEntity] {
        // Burn-after-reading messages that are unread.
        let exprBurnAt = MessageEntity.Properties.isBAR == true && MessageEntity.Properties.burnAt == 0
        // Undeleted messages.
        let exprDeletedAt = MessageEntity.Properties.deletedAt == 0
        // Messages from n days ago: createdAt <= now - 30days
        let now = Int64(Date().currentTimestamp)
        let nDaysAgo = now - Int64(olderThanSeconds)  // 30 days in seconds
        let exprCreatedAt = MessageEntity.Properties.createdAt <= nDaysAgo

        let data: [MessageEntity]? = try? database.getObjects(
            fromTable: currentTableName,
            where: exprBurnAt && exprDeletedAt && exprCreatedAt,
            orderBy: orderByCreatedAtDesc,
            limit: 100  // Limit to 100 burn-after-reading messages
        )

        return data ?? []
    }

    // MARK: - Query Helpers

    func _listWith(
        expression: WCDBSwift.Expression,
        orderBy: [OrderBy],
        limit: Int? = 20
    ) throws -> [MessageEntity] {
        let now = Int64(Date().currentTimestamp)
        // Undeleted messages.
        let exprDeletedAt = MessageEntity.Properties.deletedAt == 0
        // The message must not be expired.
        let exprBurnAt = MessageEntity.Properties.burnAt == 0 || MessageEntity.Properties.burnAt > now

        let data: [MessageEntity]
        if let limit {
            data = try database.getObjects(
                fromTable: currentTableName,
                where: expression && exprDeletedAt && exprBurnAt,
                orderBy: orderBy,
                limit: limit
            )
        } else {
            data = try database.getObjects(
                fromTable: currentTableName,
                where: expression && exprDeletedAt && exprBurnAt,
                orderBy: orderBy
            )
        }
        // Check deletedEventOpr for recalled messages.
        let ids = data.map { $0.id }
        let deletedEventOpr = DeletedEventOpr.shared
        let recalledIds = deletedEventOpr.find(ids: ids)

        if !recalledIds.isEmpty {
            for el in data where recalledIds.contains(el.id) {
                el.type = .recall
            }
        }

        return data
    }
}
