//
//  RemoteResourceRequestSignerTests.swift
//  MossClientNetTests
//

import Foundation
import MossClientNet
import MossNostrKit
import XCTest

final class ResourceRequestTestDelegate: NetworkEnvironmentDelegate {
    var keyPair: KeyPair?
    private(set) var keyPairReadCount = 0

    var userAgent = "test-agent"
    var deviceID = "test-device-id"
    var domain = "example.com"
    var encryptedFileSalt: String?

    var networkEnvironmentApiEncryptEnabled: Bool {
        false
    }

    var currentKeyPair: KeyPair? {
        keyPairReadCount += 1
        return keyPair
    }

    var baseURL: String {
        "https://" + domain
    }
}

final class RemoteResourceRequestSignerTests: XCTestCase {
    func testSignedHeadersUseCurrentAccountAndHostHeaders() throws {
        let delegate = ResourceRequestTestDelegate()
        let keyPair = try XCTUnwrap(KeyPair(privateKeyHex: String(repeating: "1", count: 64)))
        delegate.keyPair = keyPair
        NetworkEnvironment.configure(delegate: delegate)
        let url = URL(string: "https://another.example/video.mp4?source=preview")!

        let headers = RemoteResourceRequestSigner.signedHeaders(url: url)

        XCTAssertEqual(delegate.keyPairReadCount, 1)
        XCTAssertEqual(headers?["Pubkey"], keyPair.publicKeyHex)
        XCTAssertEqual(headers?["User-Agent"], delegate.userAgent)
        XCTAssertEqual(headers?["Device-ID"], delegate.deviceID)
        XCTAssertFalse(headers?["Sign"]?.isEmpty ?? true)
    }

    func testMissingAccountPreservesOriginalRequest() {
        let delegate = ResourceRequestTestDelegate()
        NetworkEnvironment.configure(delegate: delegate)
        var request = URLRequest(url: URL(string: "https://example.com/video.mp4")!)
        request.setValue("bytes=0-1023", forHTTPHeaderField: "Range")

        let result = RemoteResourceRequestSigner.signedRequest(request)

        XCTAssertEqual(result, request)
        XCTAssertEqual(delegate.keyPairReadCount, 1)
        XCTAssertNil(RemoteResourceRequestSigner.signedHeaders(url: request.url!))
    }

    func testSigningReadsLatestAccountAndPreservesRequest() throws {
        let delegate = ResourceRequestTestDelegate()
        let firstKeyPair = try XCTUnwrap(KeyPair(privateKeyHex: String(repeating: "1", count: 64)))
        let secondKeyPair = try XCTUnwrap(KeyPair(privateKeyHex: String(repeating: "2", count: 64)))
        delegate.keyPair = firstKeyPair
        NetworkEnvironment.configure(delegate: delegate)
        var request = URLRequest(url: URL(string: "https://example.com/image.jpg?size=large")!)
        request.httpMethod = "POST"
        request.httpBody = Data("body".utf8)
        request.setValue("bytes=0-1023", forHTTPHeaderField: "Range")

        let first = RemoteResourceRequestSigner.signedRequest(request)
        delegate.keyPair = secondKeyPair
        let second = RemoteResourceRequestSigner.signedRequest(request)

        XCTAssertEqual(first.value(forHTTPHeaderField: "Pubkey"), firstKeyPair.publicKeyHex)
        XCTAssertEqual(second.value(forHTTPHeaderField: "Pubkey"), secondKeyPair.publicKeyHex)
        XCTAssertEqual(second.url, request.url)
        XCTAssertEqual(second.httpMethod, request.httpMethod)
        XCTAssertEqual(second.httpBody, request.httpBody)
        XCTAssertEqual(second.value(forHTTPHeaderField: "Range"), "bytes=0-1023")
    }

    func testRequestWithoutURLDoesNotReadCurrentAccount() {
        let delegate = ResourceRequestTestDelegate()
        NetworkEnvironment.configure(delegate: delegate)
        var request = URLRequest(url: URL(string: "https://example.com")!)
        request.url = nil

        XCTAssertEqual(RemoteResourceRequestSigner.signedRequest(request), request)
        XCTAssertEqual(delegate.keyPairReadCount, 0)
    }
}
