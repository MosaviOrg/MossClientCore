//
//  MessageVersionResolverTests.swift
//  MossClientRelayTests
//

import Foundation
import MossKit
import MossNostrKit
import XCTest

@testable import MossClientRelay

// MARK: - Test Case Models

/// JSON test-case structure.
private struct TestCase: Codable {
    let expectedVersion: String?
    let expectedLocalization: String?
    let events: [NostrEvent]

    enum CodingKeys: String, CodingKey {
        case expectedVersion = "expected_version"
        case expectedLocalization = "expected_localization"
        case events
    }
}

final class MessageVersionResolverTests: XCTestCase {

    private let decryptKey = "moss-relay-test-key-000000000000"
    private var encryptedRulesURL: URL?
    private var originalConfig: MessageVersionConfig?
    private var resolver: MessageVersionResolver!

    override func setUpWithError() throws {
        resolver = MessageVersionResolver.shared
        originalConfig = resolver.config

        let rulesURL = try XCTUnwrap(
            Bundle.module.url(forResource: "MessageVersionRules", withExtension: "json")
        )
        let rulesData = try Data(contentsOf: rulesURL)
        let sealedData = try AESGCM.seal(
            rulesData,
            using: Data(decryptKey.utf8)
        )
        let encryptedRulesURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("MessageVersionRules-\(UUID().uuidString).txt")
        try sealedData.base64EncodedString().write(
            to: encryptedRulesURL,
            atomically: true,
            encoding: .utf8
        )
        self.encryptedRulesURL = encryptedRulesURL
        try resolver.loadConfig(at: encryptedRulesURL, decryptKey: decryptKey)
    }

    override func tearDownWithError() throws {
        if let encryptedRulesURL {
            try? FileManager.default.removeItem(at: encryptedRulesURL)
        }
        resolver.config = originalConfig
        encryptedRulesURL = nil
        originalConfig = nil
        resolver = nil
    }

    // MARK: - Config Loading

    func testConfigLoaded() throws {
        XCTAssertNotNil(resolver.config, "The config should be loaded")
        XCTAssertFalse(resolver.config?.rules.isEmpty ?? true, "The rules should not be empty")
    }

    // MARK: - JSON Test Cases

    func testJSONTestCases() throws {
        let url = try XCTUnwrap(
            Bundle.module.url(forResource: "MessageVersionTestCase", withExtension: "json")
        )

        let data = try Data(contentsOf: url)
        let decoder = JSONDecoder()
        let testCases = try decoder.decode([TestCase].self, from: data)

        for testCase in testCases {
            let expectedVersion = testCase.expectedVersion
            let expectedLocalization = testCase.expectedLocalization

            for event in testCase.events {
                let result = resolver.resolve(tags: event.tags, content: event.content)

                XCTAssertEqual(
                    result?.version,
                    expectedVersion,
                    "Event \(event.id) should match version \(String(describing: expectedVersion)), but got \(String(describing: result?.version)). Tags: \(event.tags)"
                )

                XCTAssertEqual(
                    result?.localization,
                    expectedLocalization,
                    "Event \(event.id) should match localization \(expectedLocalization ?? "nil"), but got \(result?.localization ?? "nil"). Tags: \(event.tags)"
                )
            }
        }
    }
}
