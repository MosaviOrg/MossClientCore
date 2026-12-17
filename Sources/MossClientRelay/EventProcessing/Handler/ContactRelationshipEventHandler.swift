//
//  ContactRelationshipEventHandler.swift
//  MossClientRelay
//

import MossClientDB
import Combine
import Foundation
import MossKit
import MossNostrKit

public class ContactRelationshipEventHandler: RelayEventHandlerProtocol {
    public weak var delegate: (any RelayEventHandlerDelegate)?
    public private(set) var eventListener: AnyCancellable?
    public var keyPair: KeyPair

    public required init(keyPair: KeyPair) {
        self.keyPair = keyPair
    }

    public func startHandler() {
        eventListener = eventPublisher.contactRelationshipSubscribeEvents
            .sink(receiveValue: { [weak self] event in
                guard let self else {
                    return
                }
                handlerEvents(data: event)
            })
    }

    public func handlerEvents(data: RelayEventPublisherData) {
        let event = data.event
        guard let event = event as? ContactRelationshipEvent else { return }
        relayEventHandlerQueue.async(group: relayEventHandlerGroup) { [weak self] in
            guard let self else {
                return
            }
            guard let contactRelationship = try? event.getRelationshipContent(using: keyPair) else {
                return
            }

            // Get the value of the a tag.
            guard let coordinates = event.replaceableEventCoordinates() else {
                return
            }
            let verifyId = coordinates.value
            // Verify createdAt.
            guard self.delegate?.createdAtVerify(id: verifyId, createdAt: event.createdAt, data: contactRelationship) == true else {
                return
            }
            let contactRelationshipOpr = ContactRelationshipOpr.shared
            let from = data.from

            if event.pubkey == self.myPubkey {
                self.handleMySent(event: event, contactRelationship: contactRelationship, from: from)
            } else {
                self.handleMyReceived(event: event, contactRelationship: contactRelationship, from: from)
            }

            // Save the contact relationship info.
            try? contactRelationshipOpr.upsert(
                event: event,
                content: contactRelationship,
                applicationName: .moss,
                isNotify: from != .historyTask
            )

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

    // MARK: - Private Methods
    private var myPubkey: String {
        self.keyPair.publicKeyHex
    }

    /// Event sent by me.
    private func handleMySent(event: ContactRelationshipEvent, contactRelationship: ContactRelationshipContent, from: RelayEventPublisherData.From) {
        let contactRelationshipOpr = ContactRelationshipOpr.shared
        let contactOpr = ContactOpr.shared

        guard let counterpartPubkey = event.getCounterpartPubkey(myPubkey: myPubkey) else {
            return
        }
        let oldEventMySent = contactRelationshipOpr.find(sourceKey: myPubkey, targetKey: counterpartPubkey)

        if contactRelationship.deleted == true, contactRelationship.deletedTime != oldEventMySent?.deletedTime {
            // If an event I sent has a record with deleted == true, delete the contact.
            // Delete the contact
            try? contactOpr.delete(pubkey: counterpartPubkey)
            // case: 4. I deleted the other party
            // Clear the chat message index; when the other party is deleted on another device, failing to clear the index on this device would leave their messages searchable here.
            try? MessageFTSOpr.shared.delete(chatId: counterpartPubkey, deletedMsgAt: contactRelationship.deletedTime)
            return
        }
        if contactRelationship.blocked == true, contactRelationship.blockedTime != oldEventMySent?.blockedTime {
            // Block action
            // Nothing to handle.
        }
        // Check whether the time has changed; do nothing if it has not.
        if contactRelationship.state != nil, contactRelationship.stateTime > oldEventMySent?.stateTime ?? 0 {
            // A value in state means I submitted a request or accepted the other party's request.

            // Look up the record sent by the other party.
            let myReceived = contactRelationshipOpr.find(sourceKey: counterpartPubkey, targetKey: myPubkey)

            guard let myReceived, myReceived.state != nil else {
                // If no event from the other party is found, they have not responded yet.
                // case: 1. I submitted a request and the other party has not responded yet
                return
            }

            if myReceived.deleted == true, myReceived.deletedTime < contactRelationship.stateTime {
                // case: 6. The other party deleted me, then I sent a new request; I submitted a request and the other party has not responded yet
                return
            }
            // case: 7. The other party deleted me, but I have not sent a new request; the other party is still my friend

            // The acceptance message time is the maximum stateTime of contactRelationship and myReceived.
            let agreeMsgCreatedAt = max(contactRelationship.stateTime, myReceived.stateTime)

            if contactRelationship.state == .apply {
                // case: 2. I sent a request and the other party accepted
                // case: 5. I deleted the other party and later added them again
                // Insert a fixed message indicating that the other party accepted my friend request.
                try? insertApprovalMsg(
                    counterpartPubkey: counterpartPubkey,
                    // The other party accepted my friend request.
                    // The applicant is myPubkey.
                    applyPubkey: myPubkey,
                    replyPubkey: counterpartPubkey,
                    createdAt: agreeMsgCreatedAt,
                    isNotify: from != .historyTask
                )
            } else if contactRelationship.state == .ok {
                // case: 3. The other party sent a request and I accepted
                // I accepted the other party's friend request.
                // Insert a fixed message indicating that I accepted the other party's friend request.
                try? insertFriendAddedMsg(
                    counterpartPubkey: counterpartPubkey,
                    // I accepted the other party's friend request.
                    // The applicant is counterpartPubkey.
                    applyPubkey: counterpartPubkey,
                    replyPubkey: myPubkey,
                    createdAt: agreeMsgCreatedAt,
                    isNotify: from != .historyTask
                )
            }
            // Insert the new contact.
            try? contactOpr.insert(pubkey: counterpartPubkey, type: .moss)
        }
    }

    /// Event sent to me.
    private func handleMyReceived(event: ContactRelationshipEvent, contactRelationship: ContactRelationshipContent, from: RelayEventPublisherData.From) {
        let contactRelationshipOpr = ContactRelationshipOpr.shared
        let contactOpr = ContactOpr.shared

        let counterpartPubkey = event.pubkey
        let oldEventMyReceived = contactRelationshipOpr.find(sourceKey: counterpartPubkey, targetKey: myPubkey)

        if contactRelationship.deleted == true, contactRelationship.deletedTime != oldEventMyReceived?.deletedTime {
            // case: 4. The other party deleted me
            // If the other party deleted me, nothing needs to be done.
            // Nothing to handle.
        }
        if contactRelationship.blocked == true, contactRelationship.blockedTime != oldEventMyReceived?.blockedTime {
            // If the other party blocked me, nothing needs to be done.
            // Nothing to handle.
        }

        // apply state and ok state,
        // and I have sent a friend request.
        // Check whether the time has changed; do nothing if it has not.
        let stateTimeCheck = contactRelationship.stateTime > oldEventMyReceived?.stateTime ?? 0
        let mySent = contactRelationshipOpr.find(sourceKey: myPubkey, targetKey: counterpartPubkey)

        guard let mySent, mySent.state != nil, contactRelationship.state != nil, stateTimeCheck else {
            // case: 1. The other party submitted a request and I have not responded yet
            return
        }
        if mySent.deleted == true {
            // Delete the contact
            try? contactOpr.delete(pubkey: counterpartPubkey)
            // case: 4. I deleted the other party; nothing further to handle
            // case: 6. Both parties deleted each other and the other party added me again; I do not need to do anything
            return
        }

        if contactOpr.find(pubkey: counterpartPubkey) != nil, contactRelationship.state == .apply {
            // If the contact already exists, nothing needs to be done.
            // case: 5: The other party deleted me and then added me again; I do not need to do anything
            return
        }
        // The acceptance message time is the maximum stateTime of contactRelationship and mySent.
        let agreeMsgCreatedAt = max(contactRelationship.stateTime, mySent.stateTime)

        if mySent.state == .apply {
            // case: 2. I sent a request and the other party accepted
            // case: 6: The other party deleted me, I sent a request to add them, and they accepted
            // Insert a fixed message indicating that the other party accepted my friend request.
            try? insertApprovalMsg(
                counterpartPubkey: counterpartPubkey,
                // The other party accepted my friend request.
                // The applicant is myPubkey.
                applyPubkey: myPubkey,
                replyPubkey: counterpartPubkey,
                createdAt: agreeMsgCreatedAt,
                isNotify: from != .historyTask
            )
        } else if mySent.state == .ok {
            // case: 3. The other party sent a request and I accepted
            // Insert a fixed message indicating that I accepted the other party's friend request.
            try? insertFriendAddedMsg(
                counterpartPubkey: counterpartPubkey,
                // I accepted the other party's friend request.
                // The applicant is counterpartPubkey.
                applyPubkey: counterpartPubkey,
                replyPubkey: myPubkey,
                createdAt: agreeMsgCreatedAt,
                isNotify: from != .historyTask
            )
        }
        // Insert the new contact.
        try? contactOpr.insert(pubkey: counterpartPubkey, type: .moss, isNotify: from != .historyTask)

        // Otherwise, save the record first and let the handling of my own sent event process it when it arrives.

    }

    /// Creates an "accepted friend request" text message event and inserts it into the database.
    /// <replyPubkey> sends the message "I accepted your friend request" to <applyPubkey>.
    /// - Parameters:
    ///   - counterpartPubkey: Used as the chatId.
    ///   - applyPubkey: The pubkey of the user who sent the friend request.
    ///   - replyPubkey: The pubkey of the user who replied to and accepted the friend request.
    /// - Returns:
    private func insertApprovalMsg(
        counterpartPubkey: String,
        applyPubkey: String,
        replyPubkey: String,
        createdAt: Int64,
        isNotify: Bool = true
    ) throws {
        try MessageOpr.shared.insert(
            chatId: counterpartPubkey,
            plaintext: "chat_single_content_new_added_opposite".localized,
            author: replyPubkey,
            recipient: applyPubkey,
            // Ensure the message's createdAt is greater than the notification's createdAt
            // to keep the messages correctly ordered.
            createdAt: createdAt + 1,
            kind: .directMessage,
            type: .startChat,
            isNotify: isNotify
        )
    }
    /// Creates a "You added xxx" text message event and inserts it into the database.
    /// This message is inserted when I accept the other party's friend request.
    private func insertFriendAddedMsg(
        counterpartPubkey: String,
        applyPubkey: String,
        replyPubkey: String,
        createdAt: Int64,
        isNotify: Bool = true
    ) throws {
        try MessageOpr.shared.insert(
            chatId: counterpartPubkey,
            plaintext: "chat_single_content_new_added_self_ios".localized,
            author: replyPubkey,
            recipient: applyPubkey,
            // Ensure the message's createdAt is greater than the notification's createdAt
            // to keep the messages correctly ordered.
            createdAt: createdAt + 1,
            kind: .directMessage,
            type: .startChatHint,
            isNotify: isNotify
        )
    }
}
