//
//  GatewayAuthTests.swift
//  MossClientNetTests
//

import Foundation
import MossClientNet
import MossNostrKit
import XCTest

final class GatewayAuthTests: XCTestCase {
    private var environmentDelegate: ResourceRequestTestDelegate!
    private var keyPair: KeyPair!

    override func setUpWithError() throws {
        try super.setUpWithError()
        environmentDelegate = ResourceRequestTestDelegate()
        NetworkEnvironment.setDelegate(environmentDelegate)
        keyPair = try XCTUnwrap(KeyPair(privateKeyHex: String(repeating: "1", count: 64)))
    }

    override func tearDown() {
        environmentDelegate = nil
        keyPair = nil
        super.tearDown()
    }

    func testExplicitKeySignsWithoutReadingCurrentAccount() {
        var request = URLRequest(url: URL(string: "https://example.com/api?value=a%2Bb&count=2")!)
        request.httpMethod = "POST"
        let body = Data("{\"message\":\"hello\"}".utf8)
        request.httpBody = body
        request.setValue("preserved", forHTTPHeaderField: "X-Custom")

        let result = GatewayAuth.signRequest(urlRequest: request, keyPair: keyPair, data: body)

        XCTAssertEqual(result.url, request.url)
        XCTAssertEqual(result.httpMethod, request.httpMethod)
        XCTAssertEqual(result.httpBody, body)
        XCTAssertEqual(result.value(forHTTPHeaderField: "X-Custom"), "preserved")
        XCTAssertEqual(result.value(forHTTPHeaderField: "User-Agent"), environmentDelegate.userAgent)
        XCTAssertEqual(result.value(forHTTPHeaderField: "Device-ID"), environmentDelegate.deviceID)
        XCTAssertEqual(result.value(forHTTPHeaderField: "Pubkey"), keyPair.publicKeyHex)
        XCTAssertNotNil(result.value(forHTTPHeaderField: "Timestamp").flatMap(Int64.init))
        XCTAssertFalse(result.value(forHTTPHeaderField: "Sign")?.isEmpty ?? true)
        XCTAssertEqual(environmentDelegate.keyPairReadCount, 0)
    }

    func testRequestWithoutURLOnlyUpdatesUserAgent() {
        var request = URLRequest(url: URL(string: "https://example.com")!)
        request.url = nil
        request.setValue("existing-device", forHTTPHeaderField: "Device-ID")
        var expected = request
        expected.setValue(environmentDelegate.userAgent, forHTTPHeaderField: "User-Agent")

        XCTAssertEqual(GatewayAuth.signRequest(urlRequest: request, keyPair: keyPair), expected)
    }

    func testSigningReadsLatestHostHeaders() {
        let request = URLRequest(url: URL(string: "https://example.com")!)
        let first = GatewayAuth.signRequest(urlRequest: request, keyPair: keyPair)
        XCTAssertEqual(first.value(forHTTPHeaderField: "User-Agent"), "test-agent")
        XCTAssertEqual(first.value(forHTTPHeaderField: "Device-ID"), "test-device-id")

        environmentDelegate.userAgent = "updated-agent"
        environmentDelegate.deviceID = "updated-device-id"
        let second = GatewayAuth.signRequest(urlRequest: request, keyPair: keyPair)

        XCTAssertEqual(second.value(forHTTPHeaderField: "User-Agent"), "updated-agent")
        XCTAssertEqual(second.value(forHTTPHeaderField: "Device-ID"), "updated-device-id")
    }
}
