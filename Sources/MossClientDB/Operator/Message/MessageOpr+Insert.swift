//
//  MessageOpr+Insert.swift
//  MOSS
//

import Foundation
import MossKit
import MossNostrKit
import WCDBSwift

extension MessageOpr {
    /// Inserts a message.
    /// If the message already exists, updates its status to success.
    @discardableResult
    public func upsert(
        event: MessageEvent,
        plaintext: String,
        messageState: MessageState = MessageState.success,
        extra: MessageExtra? = nil
    ) throws -> MessageEntity {
        return try baseUpsert(
            event: event,
            plaintext: plaintext,
            messageState: messageState,
            extra: extra
        )
    }

    /// Replaces the message in the database with the given entity.
    public func replace(with entity: MessageEntity) throws {
        try database.insertOrReplace(entity, intoTable: currentTableName)
        // Insert into the full-text search table.
        try? messageFTSOpr.insert(msgEntity: entity)
    }

    /// Inserts messages in batch.
    public func insertMany(data: [(event: MessageEvent, plaintext: String, extra: MessageExtra?)], isNotify: Bool = false) -> [MessageEntity] {
        let entitys = data.compactMap { (event, plaintext, extra) -> MessageEntity? in
            return try? baseUpsert(
                event: event,
                plaintext: plaintext,
                messageState: .success,
                extra: extra,
                isNotify: isNotify
            )
        }
        return entitys
    }

    /// Inserts service account / team account messages.
    public func insertServerMsg(entities: [MessageEntity]) {
        for entity in entities {
            processMessageServerText(with: entity)
        }

        try? database.insertOrReplace(entities, intoTable: currentTableName)
        // No need to insert into the full-text search table.
    }

    /// Inserts a message manually.
    /// Mainly used to insert local messages such as notification messages.
    /// isUpdateChat: Whether to update the chat list.
    public func insert(
        chatId: String,
        plaintext: String,
        author: String,
        recipient: String,
        createdAt: Int64,
        kind: EventKind,
        type: MessageType,
        isUpdateChat: Bool = true,
        isNotify: Bool = true
    ) throws {
        let event = UnsignedNostrEvent(
            content: plaintext,
            kind: kind,
            tags: [
                Tag.pubkey(recipient),
                Tag.messageType(type.rawValue)
            ],
            createdAt: createdAt
        )
        event.hashId(pubkey: author)

        let object = MessageEntity(
            id: event.id ?? NostrUtils.generateEventId(),
            pubkey: author,
            kind: kind,
            content: plaintext,
            tags: event.tags,
            createdAt: createdAt,
            plaintext: plaintext,
            chatId: chatId,
            type: type.rawValue,
            state: .success
        )
        try database.insertOrIgnore(object, intoTable: currentTableName)
        // Insert into the full-text search table.
        try? messageFTSOpr.insert(msgEntity: object)

        if isUpdateChat {
            // New message: update the chat list.
            let chatType = MessageEntity.getChatType(kind)
            // Notify that the chat list was updated.
            ChatOpr.shared.showChat(id: chatId, type: chatType, isNotify: isNotify)
            if isNotify {
                NotificationCenter.default.post(name: .NewMessageDidReceived, object: object)
            }
        }
    }

    // MARK: - Private Methods

    @discardableResult
    private func baseUpsert(
        event: MessageEvent,
        plaintext: String,
        messageState: MessageState = MessageState.success,
        extra: MessageExtra? = nil,
        isNotify: Bool = true
    ) throws -> MessageEntity {
        if let data = find(id: event.id) {
            return try handleExistingMessage(existingData: data, event: event, plaintext: plaintext, extra: extra, isNotify: isNotify)
        } else {
            return try insertNewMessage(event: event, plaintext: plaintext, messageState: messageState, extra: extra, isNotify: isNotify)
        }
    }

    // Handles an existing message.
    private func handleExistingMessage(
        existingData: MessageEntity,
        event: MessageEvent,
        plaintext: String,
        extra: MessageExtra?,
        isNotify: Bool = true
    ) throws -> MessageEntity {
        // If a history record is found and it is a recall, update createdAt.
        if existingData.type == .recall {
            try updateCreatedAt(id: event.id, createdAt: event.createdAt)
            // Do not send a notification.
            return existingData
        }

        // The inner event is complete: overwrite plaintext and update extra.eventIntegrity.
        // existingData.extra == nil is equivalent to eventIntegrity == true,
        // so eventIntegrity only needs updating when existingData.extra exists.
        if let extra, extra.eventIntegrity == true, var existingExtra = existingData.extra {
            existingExtra.eventIntegrity = true
            try updateExtra(id: event.id, extra: existingExtra)
            try updatePlaintext(id: event.id, plaintext: plaintext)
            existingData.extra = existingExtra
        }

        // Update status to success; update() sends the Message update notification internally.
        try updateState(id: event.id, state: .success)
        existingData.state = .success
        return existingData
    }

    // Handles inserting a new message.
    private func insertNewMessage(
        event: MessageEvent,
        plaintext: String,
        messageState: MessageState,
        extra: MessageExtra?,
        isNotify: Bool
    ) throws -> MessageEntity {
        // Insert the message.
        let data = try _insert(event: event, plaintext: plaintext, messageState: messageState, extra: extra)
        // A recall that arrived before the message only counts if it came from the sender.
        let deletedEventOpr = DeletedEventOpr.shared
        deletedEventOpr.resolvePendingRecalls(messageId: data.id, messageAuthor: data.pubkey)
        if deletedEventOpr.find(id: data.id) != nil {
            // Same as find(id:): a recalled message is shown as a recall.
            data.type = .recall
        }

        // Greeting messages do not update the chat list or send notifications,
        // because the users are not friends yet.
        if event.firstValueForTagName(.greetings) != nil {
            return data
        }

        // Post the notification before ChatOpr: refresh the Message view first, then update the chat list.
        // Otherwise, the unread count on the message page can be inaccurate in some cases.
        if isNotify {
            NotificationCenter.default.post(name: .NewMessageDidReceived, object: data)
        }
        // New message: update the chat list.
        let chatType = MessageEntity.getChatType(event.kind)
        // Notify that the chat list was updated.
        ChatOpr.shared.showChat(id: data.chatId, type: chatType, isNotify: isNotify)

        return data
    }

    @discardableResult
    private func _insert(
        event: MessageEvent,
        plaintext: String,
        messageState: MessageState? = nil,
        extra: MessageExtra? = nil
    ) throws -> MessageEntity {
        let object = try generateEntity(
            from: event,
            plaintext: plaintext,
            messageState: messageState,
            extra: extra
        )
        if object.type == .greeting {
            // If this is a greeting message, insert an "above is the greeting" message.
            appendGreetingHintMsg(
                counterpartPubkey: object.chatId,
                createdAt: event.createdAt
            )
        }

        try database.insertOrIgnore(object, intoTable: currentTableName)
        // Insert into the full-text search table.
        try? messageFTSOpr.insert(msgEntity: object)
        return object
    }

    /// Inserts an "above is the greeting" message.
    private func appendGreetingHintMsg(counterpartPubkey: String, createdAt: Int64) {
        // Ensure there is only one greeting message.

        // Fetch the existing greeting message.
        let entity: MessageEntity? = try? database.getObject(
            fromTable: currentTableName,
            where: MessageEntity.Properties.chatId == counterpartPubkey && MessageEntity.Properties._type == MessageType.greetingHint.rawValue
        )
        if let entity {
            // If it exists and its time is later, keep it.
            if entity.createdAt > createdAt {
                return
            } else {
                // Otherwise delete the old greeting message.
                delete(id: entity.id)
            }
        }
        // Insert the new greeting message.
        try? insert(
            chatId: counterpartPubkey,
            plaintext: "chat_single_content_new_added_greetings_sector".localized,
            author: myPubkey,
            recipient: counterpartPubkey,
            createdAt: createdAt + 1,
            kind: .directMessage,
            type: .greetingHint,
            isUpdateChat: false  // Do not update the chat table
        )
    }
}
