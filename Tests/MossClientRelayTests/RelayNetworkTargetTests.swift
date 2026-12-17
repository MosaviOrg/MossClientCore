//
//  RelayNetworkTargetTests.swift
//  MossClientRelayTests
//

import Foundation
import MossNostrKit
import Moya
@testable import MossClientRelay
import XCTest

final class RelayNetworkTargetTests: XCTestCase {
    func testRelayInfoTargetPreservesNIP11Request() {
        let target = GetRelayInfoTarget(
            relayURL: URL(string: "wss://relay.example.com")!
        )

        XCTAssertEqual(target.baseURL.absoluteString, "https://relay.example.com")
        XCTAssertEqual(target.path, "")
        XCTAssertEqual(target.method, .get)
        XCTAssertEqual(target.headers?["Accept"], "application/nostr+json")
        guard case .requestPlain = target.task else {
            return XCTFail("Relay info requests should remain requestPlain")
        }
    }

    func testGatewayQueryTargetPreservesRequestShape() throws {
        let target = MossRelayApi(
            type: .queryEvents(filters: [Filter(events: ["event-id"])])
        )

        XCTAssertEqual(target.path, "/v2/ws/query")
        XCTAssertEqual(target.method, .post)
        guard case .requestJSONEncodable(let payload) = target.task else {
            return XCTFail("Gateway relay queries should keep a JSON body")
        }

        let data = try JSONEncoder().encode(TestAnyEncodable(payload))
        let json = try XCTUnwrap(
            JSONSerialization.jsonObject(with: data) as? [String: Any]
        )
        let filters = try XCTUnwrap(json["filters"] as? [[String: Any]])
        XCTAssertEqual(filters.first?["#e"] as? [String], ["event-id"])
    }
}

private struct TestAnyEncodable: Encodable {
    private let value: any Encodable

    init(_ value: any Encodable) {
        self.value = value
    }

    func encode(to encoder: Encoder) throws {
        try value.encode(to: encoder)
    }
}
