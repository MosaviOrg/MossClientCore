//
//  MessageEventHandler.swift
//  MossClientRelay
//

import MossClientDB
import MossClientCore
import Combine
import Foundation
import MossNostrKit
import UIKit

/// The handler for all message events.
public class MessageEventHandler: RelayEventHandlerProtocol {

    public struct ProcessMessage {
        public let event: MessageEvent
        public let plaintext: String
        public var extra: MessageExtra?
    }

    public private(set) var eventListener: AnyCancellable?

    public var keyPair: KeyPair

    public required init(keyPair: KeyPair) {
        self.keyPair = keyPair
    }

    public func startHandler() {
        eventListener = eventPublisher.messageSubscribeEvents
            .sink(receiveValue: { [weak self] data in
                guard let self else {
                    return
                }
                handlerEvents(data: data)
            })
    }

    public func handlerEvents(data: RelayEventPublisherData) {
        let event = data.event
        guard let event = event as? MessageEvent else { return }
        relayEventHandlerQueue.async(group: relayEventHandlerGroup) { [weak self] in
            guard let self else {
                return
            }
            do {
                let msg = try self.processMessageEvent(event: event, from: data.from)
                #if !DEBUG
                    MSLogger.info(
                        "MessageEventHandler processed event id: \(event.id), kind: \(event.kind.rawValue), createdAt: \(event.createdAt)",
                        category: .relay
                    )
                #endif

                let messageOpr = MessageOpr.shared
                try messageOpr.upsert(event: event, plaintext: msg.plaintext, extra: msg.extra)
            } catch {
                MSLogger.error(
                    "MessageEventHandler failed event id: \(event.id), kind: \(event.kind.rawValue), error: \(error)",
                    category: .relay
                )
            }
        }
    }

    public func processMessageEvent(
        event: MessageEvent,
        extra _extra: MessageExtra? = nil,
        from: RelayEventPublisherData.From
    ) throws -> ProcessMessage {
        // Events sent by the server require verifying that the event pubkey is correct.
        guard validateEventSender(event: event) else {
            MSLogger.error(
                "MessageEventHandler validateEventSender failed, eventId: \(event.id), kind: \(event.kind.rawValue), from: \(from)",
                category: .relay
            )
            throw RelayEventHandlerError.validateSenderFailed
        }

        var extra: MessageExtra? = _extra

        // Record messages sent by the server.
        // This must be marked before saving to the database; otherwise the chat message avatar and name would show the server's public key.
        if isFromService(event: event) {
            let fromServiceExtra = MessageExtra(isFromService: true)
            extra = extra?.merge(fromServiceExtra) ?? fromServiceExtra
        }

        // Messages with an incompatible version are saved to the database without parsing and reprocessed after the user upgrades the app.
        if UIApplication.isCurrentVersion(
            atLeast: event.firstValueForTagName(.version)
        ) == false {
            return ProcessMessage(event: event, plaintext: "", extra: extra)
        }

        let myPubkey = keyPair.publicKeyHex
        var plaintext = ""

        if let dm = event as? MessageEventOfDM {
            plaintext = try dm.decryptedContent(using: keyPair)
        } else if let gm = event as? MessageEventOfGroup {
            // GroupMessageEvent and GroupBARMessageEvent
            plaintext = gm.content
        } else if let cm = event as? MessageEventOfChannel {
            // Channel message content is plaintext.
            plaintext = cm.content
        } else {
            MSLogger.error(
                "MessageEventHandler unsupported eventId: \(event.id), kind: \(event.kind.rawValue), from: \(from)",
                category: .relay
            )
            throw RelayEventHandlerError.unsupportedEvent
        }

        // Voice messages obtained from subscriptions or new messages and sent by someone else are marked as unplayed.
        if event.type == MessageType.voice.rawValue, event.pubkey != myPubkey {
            if shouldMarkVoiceMessageAsUnplayed(from: from) {
                let playedExtra = MessageExtra(isPlayed: false)
                extra = extra?.merge(playedExtra) ?? playedExtra
            }
        }

        let msg = ProcessMessage(event: event, plaintext: plaintext, extra: extra)
        return msg
    }

    /// Events sent by the server require verifying that the event pubkey matches the expected value.
    private func validateEventSender(event: MessageEvent) -> Bool {
        // Voice call messages sent by the server
        if event.type == MessageType.call.rawValue,
           RelayEnvironment.isVoiceCallMsgServerPubkey(event.pubkey) == false {
            return false
        }

        // Group voice call messages sent by the server
        if event.type == MessageType.groupCall.rawValue,
           RelayEnvironment.isVoiceCallMsgServerPubkey(event.pubkey) == false {
            return false
        }

        return true
    }

    /// Determines whether the message came from the server.
    private func isFromService(event: MessageEvent) -> Bool {
        return RelayEnvironment.isServicePubkey(event.pubkey)
    }

    /// Determines whether the current message source requires marking voice messages as unplayed.
    private func shouldMarkVoiceMessageAsUnplayed(from: RelayEventPublisherData.From) -> Bool {
        switch from {
        case .commonSubscriber, .channelAggregateSubscriber, .newestTask, .versionUpgrade:
            return true
        default:
            return false
        }
    }
}
