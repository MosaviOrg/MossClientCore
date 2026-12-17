//
//  MessageOpr+ChatList.swift
//  MOSS
//

import Foundation
import MossKit
import WCDBSwift

public struct ChatListMessageSummary {
    /// Used to verify that the cached lastMsg is still the current last message.
    public var lastMessageID: String?
    /// Used for sorting the chat list.
    public var lastMessageAt: Int64 = 0
    /// Used to register the list refresh time for the last burn-after-reading message.
    public var lastMessageBurnAt: Int64?
    /// Used for badge display and total unread count calculation.
    public var unreadCount: Int = 0
}

// MARK: - Chat List
extension MessageOpr {
    /// Batch-queries the lightweight message summaries needed for chat list sorting and unread counts.
    public func getChatListMessageSummaries(chatIds: [String]) -> [String: ChatListMessageSummary] {
        guard !chatIds.isEmpty else {
            return [:]
        }

        var summaries: [String: ChatListMessageSummary] = [:]
        // Query in batches so the number of chatIds does not exceed SQLite's variable limit.
        let batchSize = 400
        for startIndex in stride(from: 0, to: chatIds.count, by: batchSize) {
            let endIndex = min(startIndex + batchSize, chatIds.count)
            let batchChatIds = Array(chatIds[startIndex..<endIndex])
            mergeLastMessageSummaries(chatIds: batchChatIds, into: &summaries)
            mergeUnreadCountSummaries(chatIds: batchChatIds, into: &summaries)
        }
        return summaries
    }

    private func mergeLastMessageSummaries(
        chatIds: [String],
        into summaries: inout [String: ChatListMessageSummary]
    ) {
        let rankedTable = "ranked_message"
        let chatIdColumn = "chat_id"
        let messageIdColumn = "message_id"
        let createdAtColumn = "created_at"
        let burnAtColumn = "burn_at"
        let rowNumberColumn = "row_number"

        let messageTable = DatabaseTableName.message
        let chatTable = DatabaseTableName.chat
        let messageChatId = MessageEntity.Properties.chatId.in(table: messageTable)
        let messageId = MessageEntity.Properties.id.in(table: messageTable)
        let messageCreatedAt = MessageEntity.Properties.createdAt.in(table: messageTable)
        let messageInsertedAt = MessageEntity.Properties.insertedAt.in(table: messageTable)
        let messageBurnAt = MessageEntity.Properties.burnAt.in(table: messageTable)
        let joinClause = Join(with: messageTable).join(chatTable).on(
            messageChatId == ChatEntity.Properties.id.in(table: chatTable)
        )
        let now = Int64(Date().currentTimestamp)
        let expression =
            messageChatId.in(chatIds) &&
            MessageEntity.Properties.deletedAt.in(table: messageTable) == 0 &&
            messageCreatedAt > ChatEntity.Properties.deletedMsgAt.in(table: chatTable) &&
            (
                messageBurnAt == 0 ||
                messageBurnAt > now
            )
        // Use the same ordering as getUndeletedLastMsg and take only the first message per chat.
        let rowNumber = Expression.windowFunction("ROW_NUMBER")
            .invoke()
            .over(
                WindowDef()
                    .partition(messageChatId)
                    .order(
                        messageCreatedAt.order(.descending),
                        messageInsertedAt.order(.descending)
                    )
            )
        let rankedMessages = StatementSelect()
            .select(
                ResultColumn(with: messageChatId).as(chatIdColumn),
                ResultColumn(with: messageId).as(messageIdColumn),
                ResultColumn(with: messageCreatedAt).as(createdAtColumn),
                ResultColumn(with: messageBurnAt).as(burnAtColumn),
                rowNumber.as(rowNumberColumn)
            )
            .from(joinClause)
            .where(expression)
        let rankedMessageTable = TableOrSubquery(with: rankedMessages).as(alias: rankedTable)
        let statementSelect = StatementSelect()
            .select(
                Column(named: chatIdColumn).in(table: rankedTable),
                Column(named: messageIdColumn).in(table: rankedTable),
                Column(named: createdAtColumn).in(table: rankedTable),
                Column(named: burnAtColumn).in(table: rankedTable)
            )
            .from(rankedMessageTable)
            .where(Column(named: rowNumberColumn).in(table: rankedTable) == 1)
        let rows = try? database.getRows(from: statementSelect)
        rows?.forEach { row in
            let chatId = row[0].stringValue
            var summary = summaries[chatId] ?? ChatListMessageSummary()
            summary.lastMessageID = row[1].stringValue
            summary.lastMessageAt = Int64(row[2].intValue)
            let burnAt = Int64(row[3].intValue)
            summary.lastMessageBurnAt = burnAt > 0 ? burnAt : nil
            summaries[chatId] = summary
        }
    }

    private func mergeUnreadCountSummaries(
        chatIds: [String],
        into summaries: inout [String: ChatListMessageSummary]
    ) {
        let messageTable = DatabaseTableName.message
        let chatTable = DatabaseTableName.chat
        let deletedEventTable = DatabaseTableName.deletedEvent
        let messageChatId = MessageEntity.Properties.chatId.in(table: messageTable)
        let messageCreatedAt = MessageEntity.Properties.createdAt.in(table: messageTable)
        let joinClause = Join(with: messageTable).join(chatTable).on(
            messageChatId == ChatEntity.Properties.id.in(table: chatTable)
        )
        let recalledMessageExpression =
            MessageEntity.Properties.id.in(table: messageTable) ==
            DeletedEventEntity.Properties.id.in(table: deletedEventTable)
        let recalledMessageQuery = StatementSelect()
            .select(1)
            .from(deletedEventTable)
            .where(recalledMessageExpression)
        // Split and group the query conditions to avoid compiler type-inference timeouts from long WCDB operator chains.
        let chatIdExpression = messageChatId.in(chatIds)
        let afterLastReadExpression =
            messageCreatedAt > ChatEntity.Properties.lastReadedAt.in(table: chatTable)
        let afterDeletedMessageExpression =
            messageCreatedAt > ChatEntity.Properties.deletedMsgAt.in(table: chatTable)
        let notDeletedExpression = MessageEntity.Properties.deletedAt.in(table: messageTable) == 0
        let notSentByMeExpression = MessageEntity.Properties.pubkey.in(table: messageTable) != myPubkey
        let notGroupCallExpression =
            MessageEntity.Properties._type.in(table: messageTable) != MessageType.groupCall.rawValue
        let notRecalledExpression = Expression.notExists(recalledMessageQuery)

        let unreadRangeExpression =
            chatIdExpression && afterLastReadExpression && afterDeletedMessageExpression
        let visibleMessageExpression =
            notDeletedExpression && notSentByMeExpression && notGroupCallExpression
        let expression = unreadRangeExpression && visibleMessageExpression && notRecalledExpression
        let statementSelect = StatementSelect()
            .select(messageChatId, MessageEntity.Properties.id.in(table: messageTable).count())
            .from(joinClause)
            .where(expression)
            .group(by: messageChatId)
        let rows = try? database.getRows(from: statementSelect)
        rows?.forEach { row in
            let chatId = row[0].stringValue
            var summary = summaries[chatId] ?? ChatListMessageSummary()
            summary.unreadCount = row[1].intValue
            summaries[chatId] = summary
        }
    }
}
