//
//  GiftWrapEventHandler+Message.swift
//  MossClientRelay
//

import MossClientDB
import MossClientCore
import Foundation
import MossNostrKit

extension GiftWrapEventHandler {
    // MARK: - Group Messages

    /// Group messages.
    func messageHandler(_ rumor: NostrEvent, originalEvent: GiftWrapEvent, from: RelayEventPublisherData.From) {
        // Record the mapping between the group message gift wrap id and the message id.
        let exist = GiftWrapEventHandler.recordGiftWrapEventIfNeeded(rumor: rumor, event: originalEvent)
        if exist {
            return
        }
        guard let msgEvent = Self.parseToGroupMessageEvent(rumor) else {
            return
        }
        do {
            let msg = try messageEventHandler.processMessageEvent(event: msgEvent, from: from)
            #if !DEBUG
                MSLogger.info(
                    "GroupMessageEventHandler processed event id: \(msgEvent.id), kind: \(msgEvent.kind.rawValue), createdAt: \(msgEvent.createdAt)",
                    category: .relay
                )
            #endif
            let messageOpr = MessageOpr.shared
            try messageOpr.upsert(event: msg.event, plaintext: msg.plaintext, extra: msg.extra)
        } catch {
            MSLogger.error("GiftWrapEventHandler messageHandler error: \(error)", category: .relay)
        }
    }

    public static func parseToGroupMessageEvent(_ rumor: NostrEvent) -> MessageEventOfGroup? {
        let subEvent = rumor.convertToSubEvent()
        let groupMessageEvent = subEvent as? MessageEventOfGroup
        return groupMessageEvent
    }
}
