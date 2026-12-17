//
//  MessageEventDecryptionTests.swift
//  MossClientRelayTests
//

import MossClientDB
import MossClientRelay
import MossKit
import MossNostrKit
import XCTest

final class MessageEventDecryptionTests: XCTestCase {
    private struct EventFactory: EventCreate {}

    private let senderPrivateKey = String(repeating: "0", count: 63) + "1"
    private let recipientPrivateKey = String(repeating: "0", count: 63) + "2"

    func testDecryptsDirectMessageContent() throws {
        let sender = try XCTUnwrap(KeyPair(privateKeyHex: senderPrivateKey))
        let recipient = try XCTUnwrap(KeyPair(privateKeyHex: recipientPrivateKey))
        let event = try EventFactory().CreateDirectMessage(
            withContent: "hello",
            toRecipient: recipient.publicKeyHex,
            signedBy: sender
        )

        XCTAssertEqual(try event.decryptedContent(using: recipient), "hello")
    }

    func testLeavesCallContentUnencrypted() throws {
        let sender = try XCTUnwrap(KeyPair(privateKeyHex: senderPrivateKey))
        let event = try VoiceCallMsgEvent(
            content: "call payload",
            tags: [Tag(name: .messageType, value: String(MessageType.call.rawValue))],
            signedBy: sender
        )

        XCTAssertEqual(try event.decryptedContent(using: sender), "call payload")
    }

    func testDecryptsTagExtraFields() throws {
        let sender = try XCTUnwrap(KeyPair(privateKeyHex: senderPrivateKey))
        let recipient = try XCTUnwrap(KeyPair(privateKeyHex: recipientPrivateKey))
        let tagExtra = try EventTagExtra(fileName: "image.jpg").encrypted(
            using: sender,
            recipientPubkey: recipient.publicKeyHex
        )
        let tagExtraString = try XCTUnwrap(tagExtra.toJsonString())
        let event = try EventFactory().CreateDirectMessage(
            withContent: "hello",
            toRecipient: recipient.publicKeyHex,
            tags: [Tag.extra(tagExtraString)],
            signedBy: sender
        )

        event.decryptedTagExtra(using: recipient)

        let decryptedString = try XCTUnwrap(event.firstValueForTagName(.extra))
        let decryptedExtra = try decryptedString.parse(to: EventTagExtra.self)
        XCTAssertEqual(decryptedExtra.fileName, "image.jpg")
    }
}
