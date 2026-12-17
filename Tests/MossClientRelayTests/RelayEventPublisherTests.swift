//
//  RelayEventPublisherTests.swift
//  MossClientRelayTests
//

import Combine
import MossClientRelay
import MossNostrKit
import XCTest

final class RelayEventPublisherTests: XCTestCase {
    private struct EventFactory: EventCreate {}

    private var cancellables: Set<AnyCancellable> = []

    override func tearDown() {
        cancellables.removeAll()
        super.tearDown()
    }

    func testRoutesDirectMessageToMessagePublisher() throws {
        let senderPrivateKey = String(repeating: "0", count: 63) + "1"
        let recipientPrivateKey = String(repeating: "0", count: 63) + "2"
        let sender = try XCTUnwrap(KeyPair(privateKeyHex: senderPrivateKey))
        let recipient = try XCTUnwrap(KeyPair(privateKeyHex: recipientPrivateKey))
        let event = try EventFactory().CreateDirectMessage(
            withContent: "message",
            toRecipient: recipient.publicKeyHex,
            signedBy: sender
        )
        let received = expectation(description: "Direct message routed")

        RelayEventPublisher.shared.messageSubscribeEvents
            .sink { data in
                XCTAssertEqual(data.event.id, event.id)
                if case .sendEvent = data.from {
                    received.fulfill()
                }
            }
            .store(in: &cancellables)

        RelayEventPublisher.shared.send(event, from: .sendEvent)

        wait(for: [received], timeout: 1)
    }
}
