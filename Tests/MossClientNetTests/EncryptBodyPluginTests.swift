//
//  EncryptBodyPluginTests.swift
//  MossClientNetTests
//

import Foundation
@testable import MossClientNet
import MossNostrKit
import Moya
import XCTest

private struct EncryptBodyTestPayload: Encodable {
    let message = "plaintext-secret"
}

private final class EncryptBodyTestTarget: EncryptedMossApiTarget {
    var encryptEnabled = true

    override var baseURL: URL {
        URL(string: "https://api.example.com")!
    }

    override var path: String {
        "/v1/test"
    }

    override var method: Moya.Method {
        .post
    }

    override var task: Moya.Task {
        .requestJSONEncodable(EncryptBodyTestPayload())
    }

    override var shouldEncrypt: Bool {
        encryptEnabled
    }

    override var headers: [String: String]? {
        ["Content-Type": "text/plain"]
    }
}

private struct KeyGenerationError: Error {}

final class EncryptBodyPluginTests: XCTestCase {
    private let plaintext = Data("{\"message\":\"plaintext-secret\"}".utf8)
    private var client: KeyPair!
    private var bot: KeyPair!

    override func setUpWithError() throws {
        try super.setUpWithError()
        client = try XCTUnwrap(KeyPair(privateKeyHex: String(repeating: "1", count: 64)))
        bot = try XCTUnwrap(KeyPair(privateKeyHex: String(repeating: "2", count: 64)))
    }

    private func makeTarget(privateKey: String?) -> EncryptBodyTestTarget {
        var target = EncryptBodyTestTarget()
        target.privateKey = privateKey
        return target
    }

    private func makeRequest() -> URLRequest {
        var request = URLRequest(url: URL(string: "https://api.example.com/v1/test")!)
        request.httpMethod = "POST"
        request.httpBody = plaintext
        return request
    }

    private func assertBlocked(
        _ request: URLRequest,
        reason: EncryptBodyPluginError,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        XCTAssertEqual(request.url?.scheme, EncryptBodyPlugin.blockedRequestScheme, file: file, line: line)
        XCTAssertEqual(request.url?.host, reason.rawValue, file: file, line: line)
        XCTAssertNil(request.httpBody, file: file, line: line)
        XCTAssertNil(request.httpBodyStream, file: file, line: line)
        XCTAssertNil(
            request.value(forHTTPHeaderField: EncryptBodyPlugin.encryptedKeyHeaderField),
            file: file,
            line: line
        )
    }

    func testEncryptsBodyAndSetsKeyHeader() throws {
        let plugin = EncryptBodyPlugin(botPubkey: { self.bot.publicKeyHex }, makeKey: { Data(repeating: 7, count: 32) })

        let prepared = plugin.prepare(makeRequest(), target: makeTarget(privateKey: client.privateKeyHex))

        XCTAssertEqual(prepared.url?.absoluteString, "https://api.example.com/v1/test")
        let body = try XCTUnwrap(prepared.httpBody)
        XCTAssertNotEqual(body, plaintext)
        XCTAssertNotNil(Data(base64Encoded: body))
        XCTAssertFalse(
            prepared.value(forHTTPHeaderField: EncryptBodyPlugin.encryptedKeyHeaderField)?.isEmpty ?? true
        )
    }

    func testMissingBotPubkeyBlocksRequest() {
        let plugin = EncryptBodyPlugin(botPubkey: { nil }, makeKey: { Data(repeating: 7, count: 32) })

        let prepared = plugin.prepare(makeRequest(), target: makeTarget(privateKey: client.privateKeyHex))

        assertBlocked(prepared, reason: .missingBotPubkey)
    }

    func testMissingPrivateKeyBlocksRequest() {
        let plugin = EncryptBodyPlugin(botPubkey: { self.bot.publicKeyHex }, makeKey: { Data(repeating: 7, count: 32) })

        let prepared = plugin.prepare(makeRequest(), target: makeTarget(privateKey: nil))

        assertBlocked(prepared, reason: .missingPrivateKey)
    }

    func testKeyGenerationFailureBlocksRequest() {
        let plugin = EncryptBodyPlugin(botPubkey: { self.bot.publicKeyHex }, makeKey: { throw KeyGenerationError() })

        let prepared = plugin.prepare(makeRequest(), target: makeTarget(privateKey: client.privateKeyHex))

        assertBlocked(prepared, reason: .keyGenerationFailed)
    }

    func testKeyEncryptionFailureBlocksRequest() {
        let plugin = EncryptBodyPlugin(botPubkey: { "not-a-pubkey" }, makeKey: { Data(repeating: 7, count: 32) })

        let prepared = plugin.prepare(makeRequest(), target: makeTarget(privateKey: client.privateKeyHex))

        assertBlocked(prepared, reason: .keyEncryptionFailed)
    }

    func testBodyEncryptionFailureBlocksRequest() {
        // AES rejects a 5-byte key, which makes body encryption fail.
        let plugin = EncryptBodyPlugin(botPubkey: { self.bot.publicKeyHex }, makeKey: { Data(repeating: 1, count: 5) })

        let prepared = plugin.prepare(makeRequest(), target: makeTarget(privateKey: client.privateKeyHex))

        assertBlocked(prepared, reason: .bodyEncryptionFailed)
    }

    func testEncryptionDisabledLeavesRequestUnchanged() {
        let plugin = EncryptBodyPlugin(botPubkey: { nil }, makeKey: { throw KeyGenerationError() })
        let target = makeTarget(privateKey: nil)
        target.encryptEnabled = false
        let request = makeRequest()

        XCTAssertEqual(plugin.prepare(request, target: target), request)
    }

    func testProcessMapsBlockedRequestFailureToPluginError() {
        let plugin = EncryptBodyPlugin(botPubkey: { nil }, makeKey: { Data(repeating: 7, count: 32) })
        let blockedURL = URL(string: "\(EncryptBodyPlugin.blockedRequestScheme)://missing-bot-pubkey")!
        let urlError = URLError(.unsupportedURL, userInfo: [NSURLErrorFailingURLErrorKey: blockedURL])
        let result: Result<Moya.Response, MoyaError> = .failure(
            .underlying(urlError, nil)
        )

        let processed = plugin.process(result, target: makeTarget(privateKey: client.privateKeyHex))

        guard case let .failure(.underlying(error, _)) = processed else {
            return XCTFail("Expected underlying failure, got \(processed)")
        }
        XCTAssertEqual(error as? EncryptBodyPluginError, .missingBotPubkey)
    }

    func testProviderFailsWithoutSendingWhenEncryptionFails() {
        let plugin = EncryptBodyPlugin(botPubkey: { nil }, makeKey: { Data(repeating: 7, count: 32) })
        let provider = MoyaProvider<EncryptBodyTestTarget>(plugins: [SortBodyPlugin(), plugin])
        let completed = expectation(description: "request completed")
        var receivedError: Error?

        provider.request(makeTarget(privateKey: client.privateKeyHex)) { result in
            if case let .failure(.underlying(error, _)) = result {
                receivedError = error
            }
            completed.fulfill()
        }

        wait(for: [completed], timeout: 10)
        XCTAssertEqual(receivedError as? EncryptBodyPluginError, .missingBotPubkey)
    }

    // MARK: - Response decryption

    private let responseKey = Data(repeating: 9, count: 32)

    private func makeResponse(body: Data, encryptedKey: String?) -> Moya.Response {
        let url = URL(string: "https://api.example.com/v1/test")!
        // The server sends the header in lowercase.
        let headers = encryptedKey.map { ["x-content-ek": $0] } ?? [:]
        let httpResponse = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: headers)
        return Response(statusCode: 200, data: body, request: URLRequest(url: url), response: httpResponse)
    }

    /// The server encrypts a response the same way the client encrypts a request, so `prepare` produces a valid
    /// response body and key header.
    private func encryptedResponseParts() throws -> (body: Data, key: String) {
        let plugin = EncryptBodyPlugin(botPubkey: { self.bot.publicKeyHex }, makeKey: { self.responseKey })
        let prepared = plugin.prepare(makeRequest(), target: makeTarget(privateKey: client.privateKeyHex))
        return (
            try XCTUnwrap(prepared.httpBody),
            try XCTUnwrap(prepared.value(forHTTPHeaderField: EncryptBodyPlugin.encryptedKeyHeaderField))
        )
    }

    private func makeEncryptedResponse() throws -> Moya.Response {
        let parts = try encryptedResponseParts()
        return makeResponse(body: parts.body, encryptedKey: parts.key)
    }

    private func assertResponseFailure(
        _ result: Result<Moya.Response, MoyaError>,
        reason: EncryptBodyPluginError,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        guard case let .failure(.underlying(error, response)) = result else {
            return XCTFail("Expected underlying failure, got \(result)", file: file, line: line)
        }
        XCTAssertEqual(error as? EncryptBodyPluginError, reason, file: file, line: line)
        XCTAssertNotNil(response, file: file, line: line)
    }

    func testDecryptsResponseWithKeyHeader() throws {
        let plugin = EncryptBodyPlugin(botPubkey: { self.bot.publicKeyHex }, makeKey: { self.responseKey })
        let response = try makeEncryptedResponse()

        let processed = plugin.process(.success(response), target: makeTarget(privateKey: client.privateKeyHex))

        XCTAssertEqual(try processed.get().data, plaintext)
    }

    func testResponseWithoutKeyHeaderPassesThrough() throws {
        let plugin = EncryptBodyPlugin(botPubkey: { nil }, makeKey: { self.responseKey })
        let response = makeResponse(body: plaintext, encryptedKey: nil)

        let processed = plugin.process(.success(response), target: makeTarget(privateKey: nil))

        XCTAssertEqual(try processed.get().data, plaintext)
    }

    func testResponseMissingBotPubkeyFails() throws {
        let plugin = EncryptBodyPlugin(botPubkey: { nil }, makeKey: { self.responseKey })
        let response = try makeEncryptedResponse()

        let processed = plugin.process(.success(response), target: makeTarget(privateKey: client.privateKeyHex))

        assertResponseFailure(processed, reason: .missingBotPubkey)
    }

    func testResponseMissingPrivateKeyFails() throws {
        let plugin = EncryptBodyPlugin(botPubkey: { self.bot.publicKeyHex }, makeKey: { self.responseKey })
        let response = try makeEncryptedResponse()

        let processed = plugin.process(.success(response), target: makeTarget(privateKey: nil))

        assertResponseFailure(processed, reason: .missingPrivateKey)
    }

    func testResponseWithInvalidBase64BodyFails() throws {
        let plugin = EncryptBodyPlugin(botPubkey: { self.bot.publicKeyHex }, makeKey: { self.responseKey })
        let response = makeResponse(body: plaintext, encryptedKey: try encryptedResponseParts().key)

        let processed = plugin.process(.success(response), target: makeTarget(privateKey: client.privateKeyHex))

        assertResponseFailure(processed, reason: .invalidResponseBody)
    }

    func testResponseKeyDecryptionFailureFails() throws {
        let plugin = EncryptBodyPlugin(botPubkey: { self.bot.publicKeyHex }, makeKey: { self.responseKey })
        let response = makeResponse(body: try encryptedResponseParts().body, encryptedKey: "not-a-nip44-payload")

        let processed = plugin.process(.success(response), target: makeTarget(privateKey: client.privateKeyHex))

        assertResponseFailure(processed, reason: .responseKeyDecryptionFailed)
    }

    func testResponseBodyDecryptionFailureFails() throws {
        let plugin = EncryptBodyPlugin(botPubkey: { self.bot.publicKeyHex }, makeKey: { self.responseKey })
        // 5 bytes is not a whole AES block, so AES decryption fails.
        let response = makeResponse(body: Data([1, 2, 3, 4, 5]).base64EncodedData(), encryptedKey: try encryptedResponseParts().key)

        let processed = plugin.process(.success(response), target: makeTarget(privateKey: client.privateKeyHex))

        assertResponseFailure(processed, reason: .responseBodyDecryptionFailed)
    }
}
