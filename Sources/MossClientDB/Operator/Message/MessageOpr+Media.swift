//
//  MessageOpr+Media.swift
//  MOSS
//

import Foundation
import MossKit
import WCDBSwift

// MARK: - Media Messages

extension MessageOpr {
    /// Finds image and video messages in the specified chat, sorted by creation time and then insertion time, descending.
    /// - Parameters:
    ///   - chatId: The chat ID.
    ///   - limit: Base page size; if more media exist within the boundary second, they are returned too so same-second messages are not missed.
    ///   - until: Find media messages at or before this time, in seconds.
    ///   - deletedMsgAt: The time the chat was deleted.
    public func listMediaWith(
        chatId: String,
        limit: Int = 20,
        until: Int64?,
        deletedMsgAt: Int64 = 0
    ) -> [MessageEntity] {
        guard until ?? Int64(Date().currentTimestamp) > deletedMsgAt else {
            return []
        }

        let exprChatId = MessageEntity.Properties.chatId == chatId
        let exprDeletedAt = MessageEntity.Properties.createdAt > deletedMsgAt
        let mediaTypes = [MessageType.image.rawValue, MessageType.video.rawValue]
        let exprMediaType = MessageEntity.Properties._type.in(mediaTypes)

        var expr = exprChatId && exprDeletedAt && exprMediaType
        if let until {
            expr = MessageEntity.Properties.createdAt <= until && expr
        }

        let data = (try? _listWith(
            expression: expr,
            orderBy: orderByCreatedAtDesc,
            limit: limit
        )) ?? []
        return completeMediaPageAtBoundary(
            data,
            chatId: chatId,
            limit: limit,
            deletedMsgAt: deletedMsgAt,
            ascending: false
        )
    }

    /// Finds image and video messages in the specified chat at or after the given time, sorted by creation time and then insertion time, ascending.
    /// - Parameters:
    ///   - chatId: The chat ID.
    ///   - limit: Base page size; if more media exist within the boundary second, they are returned too so same-second messages are not missed.
    ///   - since: Find media messages at or after this time, in seconds.
    ///   - deletedMsgAt: The time the chat was deleted.
    public func listMediaWith(
        chatId: String,
        limit: Int = 20,
        since: Int64,
        deletedMsgAt: Int64 = 0
    ) -> [MessageEntity] {
        let newestTimestamp = Int64(Date().currentTimestamp)
        guard since <= newestTimestamp else {
            return []
        }

        let exprChatId = MessageEntity.Properties.chatId == chatId
        let exprDeletedAt = MessageEntity.Properties.createdAt > deletedMsgAt
        let exprCreatedAt = MessageEntity.Properties.createdAt >= since
        let mediaTypes = [MessageType.image.rawValue, MessageType.video.rawValue]
        let exprMediaType = MessageEntity.Properties._type.in(mediaTypes)
        let expr = exprChatId && exprDeletedAt && exprCreatedAt && exprMediaType

        let data = (try? _listWith(
            expression: expr,
            orderBy: orderByCreatedAtAsc,
            limit: limit
        )) ?? []
        return completeMediaPageAtBoundary(
            data,
            chatId: chatId,
            limit: limit,
            deletedMsgAt: deletedMsgAt,
            ascending: true
        )
    }

    /// Finds image and video messages in the specified chat and time range, sorted by creation time and then insertion time, descending.
    /// - Parameters:
    ///   - chatId: The chat ID.
    ///   - since: Find media messages at or after this time, in seconds.
    ///   - until: Find media messages at or before this time, in seconds.
    ///   - deletedMsgAt: The time the chat was deleted.
    public func listMediaWith(
        chatId: String,
        since: Int64,
        until: Int64?,
        deletedMsgAt: Int64 = 0
    ) -> [MessageEntity] {
        let upperBound = until ?? Int64(Date().currentTimestamp)
        guard upperBound >= since, upperBound > deletedMsgAt else {
            return []
        }

        let exprChatId = MessageEntity.Properties.chatId == chatId
        let exprDeletedAt = MessageEntity.Properties.createdAt > deletedMsgAt
        let exprSince = MessageEntity.Properties.createdAt >= since
        let exprUntil = MessageEntity.Properties.createdAt <= upperBound
        let mediaTypes = [MessageType.image.rawValue, MessageType.video.rawValue]
        let exprMediaType = MessageEntity.Properties._type.in(mediaTypes)
        let expr = exprChatId && exprDeletedAt && exprSince && exprUntil && exprMediaType

        return (try? _listWith(
            expression: expr,
            orderBy: orderByCreatedAtDesc,
            limit: nil
        )) ?? []
    }
}

private extension MessageOpr {
    func completeMediaPageAtBoundary(
        _ data: [MessageEntity],
        chatId: String,
        limit: Int,
        deletedMsgAt: Int64,
        ascending: Bool
    ) -> [MessageEntity] {
        guard data.count >= limit, let boundaryCreatedAt = data.last?.createdAt else {
            return data
        }

        let boundaryMedia = listWithSameCreatedAt(
            chatId: chatId,
            createdAt: boundaryCreatedAt,
            deletedMsgAt: deletedMsgAt
        ).filter { $0.type == .image || $0.type == .video }
        let loadedIDs = Set(data.map(\.id))
        let completedData = data + boundaryMedia.filter { !loadedIDs.contains($0.id) }
        return completedData.sorted {
            if $0.createdAt != $1.createdAt {
                return ascending
                    ? $0.createdAt < $1.createdAt
                    : $0.createdAt > $1.createdAt
            }
            let lhsInsertedAt = $0.insertedAt ?? 0
            let rhsInsertedAt = $1.insertedAt ?? 0
            if lhsInsertedAt != rhsInsertedAt {
                return ascending
                    ? lhsInsertedAt < rhsInsertedAt
                    : lhsInsertedAt > rhsInsertedAt
            }
            return ascending ? $0.id < $1.id : $0.id > $1.id
        }
    }
}
