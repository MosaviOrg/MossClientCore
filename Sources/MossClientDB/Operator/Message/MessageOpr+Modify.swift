//
//  MessageOpr+Modify.swift
//  MOSS
//

import MossNostrKit
import MossKit
import UIKit

extension MessageOpr {
    public func generateEntity(
        from event: MessageEvent,
        plaintext: String,
        messageState: MessageState? = nil,
        extra: MessageExtra? = nil
    ) throws -> MessageEntity {
        guard let chatId: String = event.getChatId(myPubkey: myPubkey) else {
            throw DatabaseOprError.notFoundChatId
        }

        let parentId = event.parentId

        let typeRawValue: Int
        // For greeting messages, ignore the messageType in tags and set it to greeting directly.
        if event.firstValueForTagName(.greetings) != nil {
            typeRawValue = MessageType.greeting.rawValue
        } else {
            typeRawValue = event.type
        }

        let object = MessageEntity(
            id: event.id,
            pubkey: event.pubkey,
            kind: event.kind,
            content: event.content,
            tags: event.tags,
            createdAt: event.createdAt,
            plaintext: plaintext,
            chatId: chatId,
            parentId: parentId,
            type: typeRawValue,
            state: messageState,
            extra: extra
        )
        // Modify message data before saving to the database.
        try modifyEntity(entity: object, event: event)

        return object
    }

    /// Modifies message data before saving to the database, mutating the entity directly.
    public func modifyEntity(entity object: MessageEntity, event: MessageEvent) throws {
        // Replace the pubkey for messages sent by the server.
        replacePubkeyIfNeeded(entity: object, event: event)
        // Check version compatibility.
        let isCompatible = UIApplication.isCurrentVersion(
            atLeast: event.firstValueForTagName(.version)
        )
        if !isCompatible {
            object.incompatible = true
            // Incompatible message: return directly.
            return
        }
        object.incompatible = nil

        // Burn-after-reading messages need the ttl saved into extra.
        processMessageBAR(with: object, event: event)
        // Burn-after-reading toggle messages need to be turned into gray notification messages.
        processMessageNotification(with: object, event: event)
        // Voice call messages need some data modified when saved,
        // both for unread counts and for lastMessage display.
        processMessageCall(with: object, event: event)
    }

    public func processMessageServerText(with entity: MessageEntity) {
        guard entity.type == .serverText else {
            return
        }

        // Strip one leading newline from the content of text that follows an image.
        var newParsedTexts = processImageTextPairs(entity.parsedTexts)
        // For text combined with images, handle the trailing newline of the text.
        newParsedTexts = processTextImagePairs(list: newParsedTexts)
        entity.parsedTexts = newParsedTexts
    }

    private func processMessageBAR(with entity: MessageEntity, event: MessageEvent) {
        // Burn-after-reading messages need the ttl saved into extra.
        guard let ttl = getTTLFromEvent(event) else {
            return
        }
        let barExtra = MessageExtra(barTTL: ttl)
        let newExtra = barExtra.merge(entity.extra)
        entity.extra = newExtra
        entity.isBAR = true
    }

    /// Burn-after-reading toggle messages need to be turned into gray notification messages.
    private func processMessageNotification(with object: MessageEntity, event: MessageEvent) {
        guard let disappearingTag = event.allTags(withTagName: .disappearing).first else {
            return
        }

        // Save the toggle state into extra.
        let openState = DisappearingTagValue(rawValue: disappearingTag.value)
        var extra = object.extra ?? MessageExtra()
        extra.barNotificationState = openState

        object.type = .disappearing
        object.extra = extra
    }

    private func processMessageCall(with entity: MessageEntity, event: MessageEvent) {
        guard entity.type == .call || entity.type == .groupCall,
              let caller = entity.tagExtra?.caller else {
            return
        }
        // Change the pubkey to the caller.
        entity.pubkey = caller
    }

    private func getTTLFromEvent(_ event: MessageEvent) -> Int? {
        guard let ttl = event.firstValueForTagName(.ttl) else {
            return nil
        }
        return Int(ttl)
    }

    /// Replaces the message pubkey according to specific rules.
    /// For server-sent messages, event.pubkey must be replaced with the acting user's pubkey so the UI shows the correct avatar, name, and other info.
    private func replacePubkeyIfNeeded(entity object: MessageEntity, event: MessageEvent) {
        guard var extra = object.extra, extra.isFromService == true else {
            return
        }
        // Record the original server pubkey.
        extra.originalPubkey = event.pubkey
        object.extra = extra
        // Replace the pubkey.
        if let replacePubkey = event.firstValueForTagName(.replace) {
            object.pubkey = replacePubkey
        }
    }
}
