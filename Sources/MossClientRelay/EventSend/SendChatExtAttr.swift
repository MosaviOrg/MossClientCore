//
//  SendChatExtAttr.swift
//  MOSS
//

import MossClientDB
import MossClientCore
import Foundation
import MossNostrKit
import MossNostrKitRelay

/// Sends contact extended attributes,
/// including nickname, remark, and similar content.
public final class SendChatExtAttr: EventCreate {
    /// Generates chat event timestamps uniformly within the current process.
    private static let createdAtGenerator = EventCreatedAtGenerator()

    private let keyPair: KeyPair

    public init(keyPair: KeyPair) {
        self.keyPair = keyPair
    }

    /// Adds an alias, remark, tags, and similar info for another user.
    public func sendEvent(
        recipient chatId: String,
        alias: String? = nil,
        remark: String? = nil,
        tags: [String]? = nil,
        isMute: Bool? = nil,
        isSticky: Bool? = nil,
        isHide: Bool? = nil,
        deletedMsgAt: Int64? = nil,
        lastReadedAt: Int64? = nil,
        saveToContacts: Bool? = nil,
        onScreenNames: Bool? = nil,
        chatting: Bool? = nil,
        completion: CommonRelayPool.EventSenderCompletion? = nil
    ) {
        do {
            var _chatExtAttr: ChatExtAttr
            if let chatEntity = ChatOpr.shared.find(id: chatId) {
                // Build ChatExtAttr from the data in the local database.
                var chatExtAttr = ChatExtAttr(
                    isMute: isMute ?? chatEntity.isMute,
                    isSticky: isSticky ?? chatEntity.isSticky,
                    isHide: isHide ?? chatEntity.isHide,
                    deletedMsgAt: deletedMsgAt ?? chatEntity.deletedMsgAt,
                    lastReadedAt: lastReadedAt ?? chatEntity.lastReadedAt,
                    chatting: chatting ?? chatEntity.chatting,
                    type: chatEntity.type.rawValue
                )
                switch chatEntity.type {
                case .dm:
                    // Look up the user's alias, remark, and tags.
                    let userMetadata = UserMetadataOpr.shared.find(pubkey: chatId)
                    chatExtAttr.alias = alias ?? userMetadata?.alias
                    chatExtAttr.remark = remark ?? userMetadata?.remark
                    chatExtAttr.tags = tags
                case .group:
                    // Query the group's remark, saveToContacts, and onScreenNames.
                    let groupMetadata = GroupMetadataOpr.shared.find(id: chatId)
                    chatExtAttr.remark = remark ?? groupMetadata?.remark
                    chatExtAttr.saveToContacts = saveToContacts ?? groupMetadata?.saveToContacts
                    chatExtAttr.onScreenNames = onScreenNames ?? groupMetadata?.onScreenNames
                case .channel:
                    // Query the channel's remark, saveToContacts, and onScreenNames.
                    let channelMetadata = ChannelMetadataOpr.shared.find(id: chatId)
                    chatExtAttr.remark = remark ?? channelMetadata?.remark
                    chatExtAttr.saveToContacts = saveToContacts ?? channelMetadata?.saveToContacts
                    chatExtAttr.onScreenNames = onScreenNames ?? channelMetadata?.onScreenNames
                case .team:
                    // Team chats do not need to send this event.
                    return
                }
                _chatExtAttr = chatExtAttr
            } else {
                // Look up the user's alias, remark, and tags.
                let userMetadata = UserMetadataOpr.shared.find(pubkey: chatId)

                // If it does not exist in the chat table,
                // build ChatExtAttr from the data in the local database.
                let chatExtAttr = ChatExtAttr(
                    alias: alias ?? userMetadata?.alias,
                    remark: remark ?? userMetadata?.remark,
                    tags: tags,
                    isMute: isMute,
                    isSticky: isSticky,
                    isHide: isHide,
                    deletedMsgAt: deletedMsgAt,
                    lastReadedAt: lastReadedAt,
                    // No data in the chat table.
                    chatting: chatting ?? false,
                    type: ChatType.dm.rawValue
                )
                _chatExtAttr = chatExtAttr
            }

            let createdAt = Self.createdAtGenerator.next(for: chatId)
            let event = try CreateChatExtAttrEvent(
                recipient: chatId,
                extAttr: _chatExtAttr,
                createdAt: createdAt,
                signedBy: keyPair
            )
            guard let commonRelayPool = RelayEnvironment.commonRelayPool() else {
                completion?(.failure(.relayConnect))
                return
            }
            commonRelayPool.publishEvent(event) { result in
                switch result {
                case .success(let relaySendEvent):
                    CommonSubscriber.recordPublishedEvent(eventId: event.id)
                    // Dispatch the event to chatExtAttrSubscribeEvents so that ChatExtAttrEventHandler handles it.
                    // The operations for this event were all completed before sending, so nothing more needs to be done here.
                    // alias, remark, and tags are special cases; their database updates are handled in ChatExtAttrEventHandler.
                    // 2024-7-10: If the event does not go through the handler, since cannot be updated, so every case must go through the handler.
                    RelayEventPublisher.shared.send(event, from: .sendEvent)
                    completion?(.success(relaySendEvent))
                case .failure(let error):
                    completion?(.failure(error))
                }
            }

        } catch {
            MSLogger.error("SendChatExtAttr send Event Error: \(error)", category: .relay)
            completion?(.failure(.eventSend))
        }
    }

    /// Adds an alias, remark, tags, and similar info for another user.
    public func sendEventAsync(
        recipient chatId: String,
        alias: String? = nil,
        remark: String? = nil,
        tags: [String]? = nil,
        isMute: Bool? = nil,
        isSticky: Bool? = nil,
        isHide: Bool? = nil,
        deletedMsgAt: Int64? = nil,
        lastReadedAt: Int64? = nil,
        saveToContacts: Bool? = nil,
        onScreenNames: Bool? = nil,
        chatting: Bool? = nil
    ) async throws -> RelaySendEvent {
        return try await withCheckedThrowingContinuation { continuation in
            sendEvent(
                recipient: chatId,
                alias: alias,
                remark: remark,
                tags: tags,
                isMute: isMute,
                isSticky: isSticky,
                isHide: isHide,
                deletedMsgAt: deletedMsgAt,
                lastReadedAt: lastReadedAt,
                saveToContacts: saveToContacts,
                onScreenNames: onScreenNames,
                chatting: chatting
            ) { result in
                switch result {
                case .success(let relaySendEvent):
                    continuation.resume(returning: relaySendEvent)
                case .failure(let error):
                    continuation.resume(throwing: error)
                }
            }
        }
    }
}
