//
//  GiftWrapEventHandler.swift
//  MossClientRelay
//

import MossClientDB
import Combine
import Foundation
import MossKit
import MossNostrKit

public class GiftWrapEventHandler: RelayEventHandlerProtocol, SignatureVerifying {

    var myPubkey: String {
        keyPair.publicKeyHex
    }
    var groupKeyOpr: GroupKeyOpr {
        GroupKeyOpr.shared
    }

    // MARK: - Initialization

    public let keyPair: KeyPair
    let messageEventHandler: MessageEventHandler

    public required init(keyPair: KeyPair) {
        self.keyPair = keyPair
        messageEventHandler = MessageEventHandler(keyPair: keyPair)
    }

    // MARK: - Events

    public private(set) var eventListener: AnyCancellable?
    public func startHandler() {
        eventListener = eventPublisher.giftWrapSubscribeEvents
            .sink(receiveValue: { [weak self] data in
                guard let self else {
                    return
                }
                relayEventHandlerQueue.async(group: relayEventHandlerGroup) { [weak self] in
                    guard let self else {
                        return
                    }
                    handlerEvents(data: data)
                }
            })
    }

    public func handlerEvents(data: RelayEventPublisherData) {
        let event = data.event
        guard let event = event as? GiftWrapEvent,
              let receiverPubkey = event.firstValueForTagName(.pubkey) else {
            return
        }
        var rumor: NostrEvent?

        // If the message was sent to myself, decrypt it with my own private key.
        if receiverPubkey == myPubkey {
            rumor = try? event.unsealedRumor(using: self.keyPair)
        } else {
            // It may have been sent to a genkey or an adminkey;
            // look up the corresponding private key in the database.
            if let groupKey = self.groupKeyOpr.find(pubkey: receiverPubkey),
               let genkey = KeyPair(privateKeyHex: groupKey.privkey) {
                rumor = try? event.unsealedRumor(using: genkey)
            } else {
                return
            }
        }
        guard let rumor else {
            return
        }
        switch rumor.kind {
        case .groupMessage, .groupBARMessage:
            self.messageHandler(rumor, originalEvent: event, from: data.from)
        default:
            return
        }
    }

    /// Decrypts a giftwrap event; decrypting events sent to myself is not supported.
    /// Looks up the pubkey in the event's p tag and finds the corresponding private key in the database to decrypt it,
    /// so this method cannot be used for giftwrap events sent to myself.
    public static func unwrapEvent(_ event: GiftWrapEvent) -> NostrEvent? {
        guard let receiverPubkey = event.firstValueForTagName(.pubkey) else {
            return nil
        }
        // It may have been sent to a genkey or an adminkey;
        // look up the corresponding private key in the database.
        if let groupKey = GroupKeyOpr.shared.find(pubkey: receiverPubkey),
           let genkey = KeyPair(privateKeyHex: groupKey.privkey) {
            let rumor = try? event.unsealedRumor(using: genkey)
            return rumor
        }
        return nil
    }

    /// Records the relationship between a giftwrap event and a rumor event.
    /// - Return: true if the rumor event has already been recorded; otherwise false.
    @discardableResult
    public static func recordGiftWrapEventIfNeeded(
        rumor: NostrEvent,
        event: GiftWrapEvent
    ) -> Bool {
        let rumorID = rumor.id
        let giftWrapID = event.id
        /*
          Normally there is no need to separately record giftwrap events that have already been handled.
          However, a groupKeyForward event is the genkey event a member sends me when inviting me to join a group.
          Because NewestEventTask re-fetches past groupKeyForward events,
          handling them again re-fetches groupApplication events, which may lead to an incorrect final group member list,
          so handled events need to be recorded.
         */
        if GiftWrapRecordOpr.shared.find(rumorId: rumorID) != nil {
            // Records from earlier versions lack the gift wrap pubkey used to authorize group recalls.
            GiftWrapRecordOpr.shared.fillWrapperPubkeyIfMissing(
                rumorId: rumorID,
                giftWrapId: giftWrapID,
                wrapperPubkey: event.pubkey
            )
            return true
        }
        try? GiftWrapRecordOpr.shared.insert(rumorId: rumorID, giftWrapId: giftWrapID, wrapperPubkey: event.pubkey)
        return false
    }
}

public enum GroupEventHandlerError: LocalizedError {
    /// Invalid group ID.
    case invalidGroupId
    /// Invalid shared key.
    case invalidSharedSecret
    /// Invalid seed.
    case invalidSeed
    /// Invalid group owner.
    case invalidOwner
    /// Invalid event.
    case invalidEvent
    /// Invalid admin signature.
    case invalidAdminSig

    public var errorDescription: String? {
        switch self {
        case .invalidGroupId:
            return "Invalid group ID"
        case .invalidSharedSecret:
            return "Invalid shared secret"
        case .invalidSeed:
            return "Invalid seed"
        case .invalidOwner:
            return "Invalid group owner"
        case .invalidEvent:
            return "Invalid event"
        case .invalidAdminSig:
            return "Invalid admin signature"
        }
    }
}
