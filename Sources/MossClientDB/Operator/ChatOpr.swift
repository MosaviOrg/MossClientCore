//
//  ChatOpr.swift
//  MOSS
//

import Foundation
import MossKit
import MossNostrKit
import WCDBSwift

public class ChatOpr: BaseOperator {
    public static let shared = ChatOpr()
    public let currentTableName = DatabaseTableName.chat

    public var chatMetadataOpr: ChatMetadataOpr {
        return ChatMetadataOpr.shared
    }

    // MARK: - Update
    public func upsert(id: String, attr: ChatExtAttr, createdAt: Int64 = 0, isNotify: Bool = true) throws {
        if find(id: id) != nil {
            try update(id: id, attr: attr, isNotify: isNotify)
        } else {
            try insert(id: id, attr: attr, createdAt: createdAt, isNotify: isNotify)
        }
    }

    public func upsert(
        id: String,
        type: ChatType,
        chatting: Bool? = nil,
        createdAt: Int64? = nil,
        isNotify: Bool = true
    ) throws {
        if find(id: id) != nil {
            try update(id: id, chatting: chatting, createdAt: createdAt, isNotify: isNotify)
        } else {
            try insert(id: id, attr: ChatExtAttr(chatting: chatting, type: type.rawValue), createdAt: createdAt ?? 0, isNotify: isNotify)
        }
    }

    /// Inserts or updates the whole record.
    public func insert(id: String, attr: ChatExtAttr, createdAt: Int64 = 0, isNotify: Bool = true) throws {
        // Cannot insert without a type
        guard let typeInt = attr.type, let type = ChatType(rawValue: typeInt) else {
            return
        }

        let object = ChatEntity(
            id: id,
            type: type,
            isMute: attr.isMute,
            isSticky: attr.isSticky,
            isHide: attr.isHide,
            deletedMsgAt: attr.deletedMsgAt,
            lastReadedAt: attr.lastReadedAt,
            unreadCount: nil,
            createdAt: createdAt,
            chatting: attr.chatting
        )

        try database.insertOrReplace(object, intoTable: currentTableName)
        if isNotify {
            NotificationCenter.default.post(name: .ChatDidUpserted, object: nil)
        }
    }

    public func update(id: String, attr: ChatExtAttr, isNotify: Bool = true) throws {
        try update(
            id: id,
            isMute: attr.isMute,
            isSticky: attr.isSticky,
            isHide: attr.isHide,
            deletedMsgAt: attr.deletedMsgAt,
            lastReadedAt: attr.lastReadedAt,
            chatting: attr.chatting,
            isNotify: false
        )
        if isNotify {
            NotificationCenter.default.post(name: .ChatDidUpserted, object: nil)
        }
    }

    /// Updates only part of the data.
    public func update(
        id: String,
        isMute: Bool? = nil,
        isSticky: Bool? = nil,
        isHide: Bool? = nil,
        deletedMsgAt: Int64? = nil,
        lastReadedAt: Int64? = nil,
        unreadCount: Int? = nil,
        metadata: String? = nil,
        chatting: Bool? = nil,
        createdAt: Int64? = nil,
        isNotify: Bool = true
    ) throws {
        var userInfo: [AnyHashable: Any] = [:]
        var props: [PropertyConvertible] = []
        var rows: [ColumnEncodable] = []
        if let isMute {
            userInfo["isMute"] = isMute
            props.append(ChatEntity.Properties.isMute)
            rows.append(isMute)
        }
        if let isSticky {
            userInfo["isSticky"] = isSticky
            props.append(ChatEntity.Properties.isSticky)
            rows.append(isSticky)
        }
        if let isHide {
            userInfo["isHide"] = isHide
            props.append(ChatEntity.Properties.isHide)
            rows.append(isHide)
        }
        if let deletedMsgAt {
            props.append(ChatEntity.Properties.deletedMsgAt)
            rows.append(deletedMsgAt)
        }
        if let lastReadedAt {
            userInfo["lastReadedAt"] = lastReadedAt
            props.append(ChatEntity.Properties.lastReadedAt)
            rows.append(lastReadedAt)
        }
        if let unreadCount {
            userInfo["unreadCount"] = unreadCount
            props.append(ChatEntity.Properties.unreadCount)
            rows.append(max(0, unreadCount))
        }
        if let chatting {
            userInfo["chatting"] = chatting
            props.append(ChatEntity.Properties.chatting)
            rows.append(chatting)
        }
        if let createdAt {
            props.append(ChatEntity.Properties.createdAt)
            rows.append(createdAt)
        }
        try database.update(
            table: currentTableName,
            on: props,
            with: rows,
            where: ChatEntity.Properties.id == id
        )
        if isNotify {
            NotificationCenter.default.post(name: .ChatDidUpserted, object: id, userInfo: userInfo)
        }
    }

    /// Silently clears the channel's server-side fallback unread count when the current unread count still equals the expected value.
    public func resetUnreadCountIfCurrent( id: String, expectedUnreadCount: Int) throws {
        let expectedCount = max(0, expectedUnreadCount)
        let props: [PropertyConvertible] = [ChatEntity.Properties.unreadCount]
        let rows: [ColumnEncodable] = [0]
        try database.update(
            table: currentTableName,
            on: props,
            with: rows,
            where: ChatEntity.Properties.id == id && ChatEntity.Properties.unreadCount == expectedCount
        )
    }

    /// Called when a new message is received; makes the chat visible in the list and notifies the chat list to refresh the message content.
    /// - Updates `isHide` only when the chat exists and is hidden, so regular messages aren't mistaken for list structure changes.
    /// - Does not create a record when the chat doesn't exist, so deleted groups or channels don't reappear because of historical messages.
    public func showChat(id: String, type: ChatType, isNotify: Bool = true) {
        // Only the raw chat table record is read here; no extra metadata query is needed.
        guard let chat = findWithoutMetadata(ids: [id]).first else {
            return
        }
        if chat.isHide {
            // When the hidden state actually changes, reuse update to send a structure-change notification with isHide.
            try? update(id: id, isHide: false, isNotify: isNotify)
        } else if isNotify {
            // An already visible chat doesn't need another write; just send a regular update notification to refresh the latest message and unread count.
            NotificationCenter.default.post(name: .ChatDidUpserted, object: id, userInfo: [:])
        }
    }

    /// Updates the chat draft info.
    public func updateDraft(id: String, draftUpdateAt: Int64? = nil, draftData: Data? = nil) throws {
        var rows: [ColumnEncodable?] = []
        if let draftData {
            rows = [
                draftData,
                draftUpdateAt ?? Int64(Date().currentTimestamp)
            ]
        } else {
            rows = [nil, draftUpdateAt]
        }
        try database.update(
            table: currentTableName,
            on: [ChatEntity.Properties.draftData, ChatEntity.Properties.draftUpdateAt],
            with: rows,
            where: ChatEntity.Properties.id == id
        )
        NotificationCenter.default.post(name: .ChatDidUpserted, object: id)
    }

    /// Updates whether ChatBar shows the voice entry.
    public func updateVoiceShown(id: String, isVoiceShown: Bool) {
        guard let data = find(id: id) else {
            return
        }
        data.isVoiceShown = isVoiceShown
        try? database.update(
            table: currentTableName,
            on: [ChatEntity.Properties.isVoiceShown],
            with: data,
            where: ChatEntity.Properties.id == data.id
        )
    }

    /// Updates whether the chat has reached the end.
    public func updateReachEnd(id: String, reachEnd: Bool) {
        try? database.update(
            table: currentTableName,
            on: [
                ChatEntity.Properties.reachEnd
            ],
            with: [reachEnd],
            where: ChatEntity.Properties.id == id
        )
    }

    // MARK: - Query

    /// Chat list query, used to display the chat list.
    /// Chat list results:
    /// 1. DMs must exist in contacts.
    /// 2. Not blocked by me in the contact relationship table.
    /// 3. Groups/channels must not be hidden and must have chatting set to true. DMs ignore the chatting field because older versions may have stored inaccurate values.
    /// 4. Other chat types, such as team accounts, are appended.
    /// 5. Groups and channels must have corresponding metadata.
    public func list() -> [ChatEntity] {
        let chatTable = DatabaseTableName.chat
        let contactTable = DatabaseTableName.contact
        let gMetadataTable = DatabaseTableName.groupMetadata
        let cMetadataTable = DatabaseTableName.channelMetadata
        let chatProps = ChatEntity.Properties.all.map { v in
            v.in(table: DatabaseTableName.chat)
        }

        /* Query the block list */
        let blocked: [String] = ContactRelationshipOpr.shared.blockedList()

        let contactExpr = ChatEntity.Properties.id.in(table: chatTable) == ContactEntity.Properties.pubkey.in(table: contactTable)
        let notHideExpr = ChatEntity.Properties.isHide.in(table: chatTable) == false
        let dmExpr = ChatEntity.Properties._type.in(table: chatTable) == ChatType.dm.rawValue

        /* DM chats require a record in the contact table */
        let dmSelect = try? database.prepareMultiSelect(on: chatProps, fromTables: [chatTable, contactTable])
        dmSelect?.where(contactExpr && notHideExpr && dmExpr)
        let dmData = try? dmSelect?.allMultiObjects()
        let dmChatList: [ChatEntity]? = dmData?.compactMap { el in
            // Filter out blocked chats
            if let c = el[chatTable] as? ChatEntity, !blocked.contains(c.id) {
                return c
            }
            return nil
        }

        let groupMetadataExpr = ChatEntity.Properties.id.in(table: chatTable) == GroupMetadataEntity.Properties.id.in(table: gMetadataTable)
        let groupExpr = ChatEntity.Properties._type.in(table: chatTable) == ChatType.group.rawValue
        let chattingExpr = ChatEntity.Properties.chatting.in(table: chatTable) == true
        /* Group chats require a record in the group metadata table */
        let groupSelect = try? database.prepareMultiSelect(on: chatProps, fromTables: [chatTable, gMetadataTable])
        groupSelect?.where(groupExpr && chattingExpr && groupMetadataExpr && notHideExpr)
        let groupData = try? groupSelect?.allMultiObjects()
        let groupChatList: [ChatEntity]? = groupData?.compactMap { el in
            return el[chatTable] as? ChatEntity
        }

        let channelMetadataExpr = ChatEntity.Properties.id.in(table: chatTable) == ChannelMetadataEntity.Properties.id.in(table: cMetadataTable)
        let channelExpr = ChatEntity.Properties._type.in(table: chatTable) == ChatType.channel.rawValue
        /* Channel chats require a record in the channel metadata table */
        let channelSelect = try? database.prepareMultiSelect(on: chatProps, fromTables: [chatTable, cMetadataTable])
        channelSelect?.where(channelExpr && chattingExpr && channelMetadataExpr && notHideExpr)
        let channelData = try? channelSelect?.allMultiObjects()
        let channelChat: [ChatEntity]? = channelData?.compactMap { el in
            return el[chatTable] as? ChatEntity
        }

        /* Other chat types, such as team accounts */
        let otherChatExpr = ChatEntity.Properties._type != ChatType.dm.rawValue
            && ChatEntity.Properties._type != ChatType.group.rawValue
            && ChatEntity.Properties._type != ChatType.channel.rawValue
        let otherChat: [ChatEntity]? = try? database.getObjects(fromTable: chatTable, where: otherChatExpr && notHideExpr)

        var result: [ChatEntity] = []
        if let dmChatList {
            result.append(contentsOf: dmChatList)
        }
        if let groupChatList {
            result.append(contentsOf: groupChatList)
        }
        if let channelChat {
            result.append(contentsOf: channelChat)
        }
        if let otherChat {
            result.append(contentsOf: otherChat)
        }

        // Query chat metadata
        result = attachMetadataToChats(chatEntities: result)

        return result
    }

    /// Queries all records.
    public func listAll() -> [ChatEntity] {
        var objects: [ChatEntity]? = try? database.getObjects(
            fromTable: currentTableName
        )
        objects = attachMetadataToChats(chatEntities: objects)
        guard let objects else {
            return []
        }
        return objects
    }

    /// Finds the specified record.
    public func find(id: String) -> ChatEntity? {
        let object: ChatEntity? = try? database.getObject(fromTable: currentTableName, where: ChatEntity.Properties.id == id)
        return attachMetadataToChatEntity(chatEntity: object)
    }

    /// Queries raw chat table records in batch, without attaching metadata.
    public func findWithoutMetadata(ids: [String]) -> [ChatEntity] {
        guard !ids.isEmpty else {
            return []
        }
        let objects: [ChatEntity]? = try? database.getObjects(
            fromTable: currentTableName,
            where: ChatEntity.Properties.id.in(ids)
        )
        return objects ?? []
    }

    /// Returns whether the chat exists. Only records with chatting=true count; hidden records don't count as existing.
    public func exist(id: String) -> Bool {
        let statementSelect = StatementSelect().select(ChatEntity.Properties.id)
        statementSelect.from(currentTableName)
        statementSelect.where(ChatEntity.Properties.id == id && ChatEntity.Properties.chatting == true)
        let data = try? database.getValue(from: statementSelect)

        return data != nil
    }

    /// Checks whether multiple chats exist and returns the IDs of existing chats. Only records with chatting=true count; hidden records don't count as existing.
    public func existingIds(ids: [String]) -> [String] {
        let statementSelect = StatementSelect().select(ChatEntity.Properties.id)
        statementSelect.from(currentTableName)
        statementSelect.where(ChatEntity.Properties.id.in(ids) && ChatEntity.Properties.chatting == true)
        let data = try? database.getColumn(from: statementSelect)

        var result: [String] = []
        data?.forEach { item in
            result.append(item.stringValue)
        }

        return result
    }

    public func isReachEnd(id: String) -> Bool {
        let statementSelect = StatementSelect().select(ChatEntity.Properties.reachEnd)
        statementSelect.from(currentTableName)
        statementSelect.where(ChatEntity.Properties.id == id)
        // Bool values are stored as int32 in the database
        if let data = try? database.getValue(from: statementSelect) {
            return data.int32Value == 1
        }
        return false
    }

    // MARK: - Private Methods
    /// Queries chat metadata and assigns it to chatEntities.
    private func attachMetadataToChats(chatEntities: [ChatEntity]?) -> [ChatEntity] {
        guard let chatEntities, !chatEntities.isEmpty else {
            return []
        }
        // Query chat metadata
        let metadataList = chatMetadataOpr.list()
        if metadataList.isEmpty {
            return chatEntities
        }

        let metadataDict = Dictionary(uniqueKeysWithValues: metadataList.map { ($0.id, $0) })
        chatEntities.forEach { chat in
            // If metadata exists, merge it into the chat
            chat.metadata = metadataDict[chat.id]
        }
        return chatEntities
    }

    private func attachMetadataToChatEntity(chatEntity: ChatEntity?) -> ChatEntity? {
        guard let chatEntity else {
            return nil
        }
        // Query chat metadata
        let metadata = chatMetadataOpr.find(id: chatEntity.id)
        chatEntity.metadata = metadata
        return chatEntity
    }
}
