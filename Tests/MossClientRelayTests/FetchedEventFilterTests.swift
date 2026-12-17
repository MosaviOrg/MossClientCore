//
//  FetchedEventFilterTests.swift
//  MossClientRelayTests
//

import Foundation
import MossClientRelay
import MossNostrKit
import XCTest

final class FetchedEventFilterTests: XCTestCase {
    private struct EventFactory: EventCreate {}

    private func signedEvent(content: String = "message") throws -> NostrEvent {
        let sender = try XCTUnwrap(KeyPair(privateKeyHex: String(repeating: "0", count: 63) + "1"))
        let recipient = try XCTUnwrap(KeyPair(privateKeyHex: String(repeating: "0", count: 63) + "2"))
        return try EventFactory().CreateDirectMessage(
            withContent: content,
            toRecipient: recipient.publicKeyHex,
            signedBy: sender
        )
    }

    /// Re-encodes the event as an HTTP response would carry it, after changing one JSON field.
    private func tampered(_ event: NostrEvent, field: String, value: String) throws -> NostrEvent {
        let data = try JSONEncoder().encode(event)
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        XCTAssertNotNil(json[field], "unexpected JSON field \(field)")
        json[field] = value
        let tamperedData = try JSONSerialization.data(withJSONObject: json)
        return try JSONDecoder().decode(NostrEvent.self, from: tamperedData)
    }

    private func flipLastHexDigit(_ hex: String) -> String {
        let last = hex.last == "0" ? "1" : "0"
        return String(hex.dropLast()) + last
    }

    private func filter(_ events: [NostrEvent]) -> [NostrEvent] {
        // A fresh verifier keeps results independent of the shared cache.
        FetchedEventFilter.validEvents(events, source: "test", verifier: ReceivedEventVerifier())
    }

    func testKeepsUntamperedEventDecodedFromJSON() throws {
        let event = try signedEvent()
        let data = try JSONEncoder().encode(event)
        let decoded = try JSONDecoder().decode(NostrEvent.self, from: data)

        XCTAssertEqual(filter([decoded]).map(\.id), [event.id])
    }

    func testDropsEventWithTamperedId() throws {
        let event = try signedEvent()
        let forged = try tampered(event, field: "id", value: flipLastHexDigit(event.id))

        XCTAssertTrue(filter([forged]).isEmpty)
    }

    func testDropsEventWithTamperedSignature() throws {
        let event = try signedEvent()
        let signature = try XCTUnwrap(event.signature)
        let forged = try tampered(event, field: "sig", value: flipLastHexDigit(signature))

        XCTAssertTrue(filter([forged]).isEmpty)
    }

    func testDropsEventWithTamperedContent() throws {
        let event = try signedEvent()
        let other = try signedEvent(content: "other message")
        let forged = try tampered(event, field: "content", value: other.content)

        XCTAssertTrue(filter([forged]).isEmpty)
    }

    func testDropsEventSignedByAnotherKey() throws {
        // A correctly signed event whose pubkey is swapped to impersonate someone else.
        let event = try signedEvent()
        let impostor = try XCTUnwrap(KeyPair(privateKeyHex: String(repeating: "0", count: 63) + "3"))
        let forged = try tampered(event, field: "pubkey", value: impostor.publicKeyHex)

        XCTAssertTrue(filter([forged]).isEmpty)
    }

    func testKeepsValidEventsAndOrderWhenSomeAreForged() throws {
        let first = try signedEvent(content: "first")
        let second = try signedEvent(content: "second")
        let forged = try tampered(first, field: "content", value: second.content)

        XCTAssertEqual(filter([first, forged, second]).map(\.id), [first.id, second.id])
    }
}
