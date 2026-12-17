//
//  DeletionEventHandler.swift
//  MossClientRelay
//

import MossClientDB
import MossClientCore
import Combine
import Foundation
import MossKit
import MossNostrKit

/// Kind 5 deletion events.
/// When a kind 5 deletion event is received, the corresponding message is recalled.
class DeletionEventHandler: RelayEventHandlerProtocol {
    var eventListener: AnyCancellable?

    var keyPair: KeyPair

    private var myPubkey: String {
        self.keyPair.publicKeyHex
    }

    required init(keyPair: KeyPair) {
        self.keyPair = keyPair
    }

    func startHandler() {
        eventListener = eventPublisher.deletionSubscribeEvents
            .sink(receiveValue: { [weak self] data in
                guard let self else {
                    return
                }
//                let event = data.event
                handlerEvents(data: data)
            })
    }

    func handlerEvents(data: RelayEventPublisherData) {
        let event = data.event
        guard let event = event as? DeletionEvent else { return }
        relayEventHandlerQueue.async(group: relayEventHandlerGroup) { [weak self] in
            guard let self else {
                return
            }
            if self.handleServiceMessageDeletionIfNeeded(event: event) {
                return
            }

            guard let recipient = event.recipient else { return }

            let chatId = self.resolvedChatId(recipient: recipient, senderPubkey: event.pubkey)

            let ids = event.deletedEventIds
            guard !ids.isEmpty else { return }

            let deletedEventOpr = DeletedEventOpr.shared
            ids.forEach { id in
                // The messages in a deletion event are actually recalled messages.
                guard let message = MessageOpr.shared.findOrignalMsg(id: id) else {
                    // The message has not arrived yet: keep the recall with its deleter and check it
                    // when the message is stored (MessageOpr.insertNewMessage). Every deleter is kept.
                    try? deletedEventOpr.insertPending(
                        chatId: chatId,
                        id: id,
                        createdAt: event.createdAt,
                        deleterPubkey: event.pubkey
                    )
                    return
                }
                // Only the sender may recall a message.
                guard deletedEventOpr.isAuthorizedRecall(
                    deleterPubkey: event.pubkey,
                    messageId: id,
                    messageAuthor: message.pubkey
                ) else {
                    MSLogger.error(
                        "DeletionEventHandler ignored recall from non-author: \(event.id), target: \(id)",
                        category: .relay
                    )
                    return
                }
                try? deletedEventOpr.insert(
                    chatId: chatId,
                    id: id,
                    createdAt: event.createdAt,
                    deleterPubkey: event.pubkey,
                    replaceExisting: true
                )
            }

            let settingsOpr = SettingsOpr.shared
            if event.pubkey == self.myPubkey {
                // Event sent by me
                // Update sinceOfCommonSubSend
                try? settingsOpr.upsertSince(name: .sinceOfCommonSubSend, value: Int(event.createdAt))
            } else {
                // Event sent by someone else
                // Update sinceOfCommonSubReceive
                try? settingsOpr.upsertSince(name: .sinceOfCommonSubReceive, value: Int(event.createdAt))
            }
        }
    }

    /// Message deletion event sent by the server: content carries the list of message ids to soft-delete.
    private func handleServiceMessageDeletionIfNeeded(event: DeletionEvent) -> Bool {
        guard RelayEnvironment.isServicePubkey(event.pubkey) else {
            return false
        }

        do {
            let ids = try event.content.parse(to: [String].self)
            // Only delete messages in the chats the event is addressed to (its p tags).
            let scope = ServiceDeletionScope(
                pubkeyTags: event.allValues(forTagName: .pubkey),
                myPubkey: myPubkey,
                groupIdForGenPubkey: { GroupKeyOpr.shared.find(pubkey: $0)?.id }
            )
            var idsByChat: [String: [String]] = [:]
            for id in Set(ids) {
                guard let message = MessageOpr.shared.findOrignalMsg(id: id) else {
                    continue
                }
                let chatType = MessageEntity.getChatType(message.kind)
                guard scope.contains(chatId: message.chatId, chatType: chatType) else {
                    MSLogger.error(
                        "DeletionEventHandler ignored service deletion outside its chat: \(event.id), target: \(id)",
                        category: .relay
                    )
                    continue
                }
                idsByChat[message.chatId, default: []].append(id)
            }
            // Server-side deletion must clear the message content and delete the FTS index.
            for (chatId, messageIds) in idsByChat {
                MessageOpr.shared.delete(ids: messageIds, chatId: chatId, isNotify: true)
            }
            try? SettingsOpr.shared.upsertSince(name: .sinceOfCommonSubReceive, value: Int(event.createdAt))
        } catch {
            MSLogger.error(
                "DeletionEventHandler service deletion content decode failed: \(event.id), error: \(error)",
                category: .relay
            )
        }

        return true
    }

    private func resolvedChatId(recipient: String, senderPubkey: String) -> String {
        if ChannelMetadataOpr.shared.find(id: recipient) != nil {
            // For a recalled channel message, recipient is the channelId.
            return recipient
        }
        if let genkey = GroupKeyOpr.shared.find(pubkey: recipient) {
            // For a recalled group message, recipient is the genPubkey.
            return genkey.id
        }
        // Recalled direct message:
        // If I recalled the message, chatId = recipient; if someone else recalled it, chatId = senderPubkey.
        return senderPubkey == myPubkey ? recipient : senderPubkey
    }
}
