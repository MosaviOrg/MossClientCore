//
//  RelayEnvironmentTests.swift
//  MossClientRelayTests
//

import Foundation
import MossClientNet
@testable import MossClientRelay
import MossNostrKit
import XCTest

final class RelayEnvironmentTests: XCTestCase {
    func testRelayRequestUsesSdkSignerWithExplicitKeyPair() throws {
        let networkDelegate = RelayNetworkEnvironmentMock()
        NetworkEnvironment.setDelegate(networkDelegate)
        let bridge = RelayEnvironmentBridgeMock()
        RelayEnvironment.configure(bridgeDelegate: bridge)
        let keyPair = try XCTUnwrap(KeyPair(privateKeyHex: String(repeating: "1", count: 64)))
        let url = URL(string: "wss://example.com/relay")!

        let request = try XCTUnwrap(RelayEnvironment.prepareRelayRequest(url: url, keyPair: keyPair))

        XCTAssertEqual(request.url, url)
        XCTAssertEqual(request.httpMethod, "GET")
        XCTAssertFalse(request.value(forHTTPHeaderField: "Sign")?.isEmpty ?? true)
        XCTAssertEqual(request.value(forHTTPHeaderField: "Pubkey"), keyPair.publicKeyHex)
        XCTAssertEqual(request.value(forHTTPHeaderField: "User-Agent"), networkDelegate.userAgent)
        XCTAssertEqual(request.value(forHTTPHeaderField: "Device-ID"), networkDelegate.deviceID)
        XCTAssertNil(networkDelegate.currentKeyPair)
    }

    func testRelayRequestReturnsNilWithoutRelayBridge() throws {
        do {
            let bridge = RelayEnvironmentBridgeMock()
            RelayEnvironment.configure(bridgeDelegate: bridge)
        }
        let keyPair = try XCTUnwrap(KeyPair(privateKeyHex: String(repeating: "1", count: 64)))
        let url = URL(string: "wss://example.com/relay")!

        XCTAssertNil(RelayEnvironment.prepareRelayRequest(url: url, keyPair: keyPair))
    }
}

private final class RelayEnvironmentBridgeMock: RelayEnvironmentBridgeDelegate {
    var relayEnvironmentCurrentTimestamp: Int64 {
        return 0
    }

    var relayEnvironmentEventFetchMode: RelayEventFetchMode {
        return .relay
    }
}

private final class RelayNetworkEnvironmentMock: NetworkEnvironmentDelegate {
    var networkEnvironmentApiEncryptEnabled = false
    var currentKeyPair: KeyPair?
    var userAgent = "test-agent"
    var deviceID = "test-device-id"
    var apiKey = "test-api-key"
    var encryptedFileSalt: String?
    var baseURL = "https://example.com"
    var chatCallURL = "https://example.com"
    var defaultRelayURLs: [String] = []
}
