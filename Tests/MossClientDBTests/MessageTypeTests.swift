//
//  MessageTypeTests.swift
//  MossClientCore
//

import XCTest
@testable import MossClientDB

/// Verifies that stored message type raw values without a matching case decode safely.
final class MessageTypeTests: XCTestCase {
    func testReservedRawValuesAreNotRegistered() {
        for rawValue in 13...17 {
            XCTAssertNil(MessageType(rawValue: rawValue))
        }
    }

    func testStoredReservedRawValuesDecodeAsUnsupported() {
        for rawValue in 13...17 {
            let message = MessageEntity(
                id: "id-\(rawValue)",
                pubkey: "pubkey",
                kind: .directMessage,
                createdAt: 1,
                chatId: "chat",
                type: rawValue
            )

            XCTAssertEqual(message.type, .unsupported)
        }
    }

    func testKnownRawValueDecodes() {
        let message = MessageEntity(
            id: "id",
            pubkey: "pubkey",
            kind: .directMessage,
            createdAt: 1,
            chatId: "chat",
            type: MessageType.channelCard.rawValue
        )

        XCTAssertEqual(message.type, .channelCard)
    }
}
