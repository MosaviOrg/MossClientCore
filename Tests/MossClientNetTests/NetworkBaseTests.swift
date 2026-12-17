//
//  NetworkBaseTests.swift
//  MossClientNetTests
//

import Foundation
import MossClientNet
import MossNostrKit
import Moya
import XCTest

typealias AppMossApiTarget = MossClientNet.MossApiTarget
typealias AppMossApiService = MossClientNet.MossApiService

private final class NetworkBaseTestTarget: AppMossApiTarget {
    override var path: String {
        "/test"
    }
}

private struct NetworkBaseTestPayload: Encodable {
    let z = 2
    let a = 1
}

private final class NetworkBaseSortedBodyTarget: AppMossApiTarget {
    override var task: Moya.Task {
        .requestJSONEncodable(NetworkBaseTestPayload())
    }
}

private final class NetworkBaseEncryptedPostTarget: EncryptedMossApiTarget {
    override var method: Moya.Method {
        .post
    }
}

private final class NetworkBaseTestService: AppMossApiService {
    override func logApiError(
        url: String,
        traceId: String,
        code: Int,
        msg: String,
        context: String
    ) {}
}

private final class NetworkBaseTestEnvironmentDelegate: NetworkEnvironmentDelegate {
    private let apiEncryptEnabled: Bool

    init(apiEncryptEnabled: Bool = true) {
        self.apiEncryptEnabled = apiEncryptEnabled
    }

    var userAgent = "test-agent"
    var deviceID = "test-device-id"

    var networkEnvironmentApiEncryptEnabled: Bool {
        apiEncryptEnabled
    }

    var currentKeyPair: KeyPair? {
        nil
    }
}

extension AppMossApiService {
    func fetchFromAppExtension<T: Codable>(_ target: AppMossApiTarget) async throws -> T {
        try await fetchData(target)
    }
}

final class NetworkBaseTests: XCTestCase {
    func testApiServiceOrderRawValue() {
        XCTAssertEqual(ApiServiceOrder.desc.rawValue, "desc")
        XCTAssertEqual(ApiServiceOrder.asc.rawValue, "asc")
    }

    func testTargetUsesCurrentNetworkDomain() {
        let delegate = NetworkBaseTestEnvironmentDelegate()
        NetworkEnvironment.configure(delegate: delegate)

        XCTAssertEqual(NetworkBaseTestTarget().baseURL.absoluteString, NetworkTool.baseUrl)
    }

    func testSortBodyPluginEncodesSortedKeys() {
        let request = URLRequest(url: URL(string: "https://example.com")!)
        let preparedRequest = SortBodyPlugin().prepare(
            request,
            target: NetworkBaseSortedBodyTarget()
        )

        XCTAssertEqual(
            preparedRequest.httpBody.flatMap { String(data: $0, encoding: .utf8) },
            "{\"a\":1,\"z\":2}"
        )
    }

    func testEncryptedTargetUsesEnvironmentSetting() {
        let enabledDelegate = NetworkBaseTestEnvironmentDelegate(
            apiEncryptEnabled: true
        )
        NetworkEnvironment.configure(delegate: enabledDelegate)

        XCTAssertTrue(NetworkBaseEncryptedPostTarget().shouldEncrypt)
        XCTAssertEqual(
            NetworkBaseEncryptedPostTarget().headers?["Content-Type"],
            "text/plain"
        )

        let disabledDelegate = NetworkBaseTestEnvironmentDelegate(
            apiEncryptEnabled: false
        )
        NetworkEnvironment.configure(delegate: disabledDelegate)

        XCTAssertFalse(NetworkBaseEncryptedPostTarget().shouldEncrypt)
        XCTAssertEqual(
            NetworkBaseEncryptedPostTarget().headers?["Content-Type"],
            "application/json"
        )
    }

    func testTracePluginCreatesStableRootAndUniqueTraceIds() {
        let request = URLRequest(url: URL(string: "https://example.com")!)
        let plugin = TracePlugin()
        let firstRequest = plugin.prepare(request, target: NetworkBaseTestTarget())
        let secondRequest = plugin.prepare(request, target: NetworkBaseTestTarget())

        XCTAssertEqual(
            firstRequest.value(forHTTPHeaderField: "Root-Trace-Id"),
            secondRequest.value(forHTTPHeaderField: "Root-Trace-Id")
        )
        XCTAssertNotEqual(
            firstRequest.value(forHTTPHeaderField: "Trace-Id"),
            secondRequest.value(forHTTPHeaderField: "Trace-Id")
        )

        let response = Response(
            statusCode: 200,
            data: Data(),
            request: firstRequest
        )
        XCTAssertEqual(
            TracePlugin.getTraceId(from: response),
            firstRequest.value(forHTTPHeaderField: "Trace-Id")
        )
    }
}
