//
//  EncryptedRemoteDownloadServiceTests.swift
//  MossClientNetTests
//

import Foundation
@testable import MossClientNet
import MossNostrKit
import XCTest

private final class EncryptedDownloadTestEnvironmentDelegate: NetworkEnvironmentDelegate {
    var userAgent = "test-agent"
    var deviceID = "test-device-id"

    var networkEnvironmentApiEncryptEnabled: Bool {
        true
    }

    var currentKeyPair = KeyPair(privateKeyHex: String(repeating: "1", count: 64))
}

final class EncryptedRemoteDownloadServiceTests: XCTestCase {
    private var environmentDelegate: EncryptedDownloadTestEnvironmentDelegate!

    override func setUp() {
        super.setUp()
        environmentDelegate = EncryptedDownloadTestEnvironmentDelegate()
        NetworkEnvironment.configure(delegate: environmentDelegate)
    }

    override func tearDown() {
        environmentDelegate = nil
        super.tearDown()
    }

    func testRelativeDownloadPathUsesNetworkEnvironmentBaseURL() {
        XCTAssertEqual(
            EncryptedMediaPathBuilder.downloadURL(from: "/media/file.bin")?.absoluteString,
            NetworkTool.baseUrl + "/media/file.bin"
        )
    }

    func testVideoThumbnailDoesNotFallbackToMainResource() {
        let source = EncryptedMessageSource(
            plaintext: "/media/video.bin",
            thumbPath: nil,
            fileKey: Data(repeating: 1, count: 32),
            kind: .video
        )

        XCTAssertNil(source.imagePath(thumbnail: true))
        XCTAssertEqual(source.imagePath(thumbnail: false), "/media/video.bin")
    }

    func testExpectedFileHashAppliesOnlyToMainResource() {
        let hash = String(repeating: "ab", count: 32)
        let source = EncryptedMessageSource(
            plaintext: "/media/image.bin",
            thumbPath: "/media/thumb.bin",
            fileKey: Data(repeating: 1, count: 32),
            kind: .image,
            fileHash: hash
        )

        XCTAssertEqual(source.expectedFileHash(forPath: "/media/image.bin"), hash)
        XCTAssertNil(source.expectedFileHash(forPath: "/media/thumb.bin"))
    }

    func testDecryptedCacheUsesAccountNamespaceAndRemotePath() throws {
        let first = EncryptedMessageSource(
            plaintext: "/media/file.mp4",
            thumbPath: nil,
            fileKey: Data(repeating: 1, count: 32),
            kind: .video
        )
        let second = EncryptedMessageSource(
            plaintext: first.plaintext,
            thumbPath: nil,
            fileKey: Data(repeating: 2, count: 32),
            kind: .video
        )

        let firstURL = EncryptedRemoteDownloadService.shared.cachedFileURL(source: first)
        let secondURL = EncryptedRemoteDownloadService.shared.cachedFileURL(source: second)

        XCTAssertEqual(firstURL, secondURL)
        let keyPair = try XCTUnwrap(environmentDelegate.currentKeyPair)
        XCTAssertTrue(firstURL.pathComponents.contains(keyPair.publicKeyHex))
        XCTAssertEqual(firstURL.pathExtension, "mp4")
        XCTAssertEqual(secondURL.pathExtension, "mp4")
    }

    func testEncryptedRequestWithoutAccountThrowsMissingKeyPair() {
        environmentDelegate.currentKeyPair = nil

        XCTAssertThrowsError(try EncryptedMediaRequestSigner.signedRequest(
            url: URL(string: "https://example.com/file.bin")!
        )) { error in
            guard case EncryptedMessageError.missingKeyPair = error else {
                return XCTFail("Expected the existing missing-account error")
            }
        }
    }

    func testEncryptedRequestWithoutEnvironmentThrowsMissingConfiguration() {
        environmentDelegate = nil

        XCTAssertThrowsError(try EncryptedMediaRequestSigner.signedRequest(
            url: URL(string: "https://example.com/file.bin")!
        )) { error in
            guard case NetworkEnvironmentError.missingConfiguration = error else {
                return XCTFail("Expected the existing missing-configuration error")
            }
        }
    }

    func testEncryptedRequestPreservesGetAndRangeHeaders() throws {
        let url = URL(string: "https://example.com/file.bin")!

        let request = try EncryptedMediaRequestSigner.signedRequest(url: url, range: 0...1023)

        XCTAssertEqual(request.url, url)
        XCTAssertEqual(request.httpMethod, "GET")
        XCTAssertEqual(request.value(forHTTPHeaderField: "Range"), "bytes=0-1023")
        XCTAssertFalse(request.value(forHTTPHeaderField: "Sign")?.isEmpty ?? true)
    }

    func testDecryptedCacheUsesAnonymousNamespaceWithoutEnvironmentDelegate() {
        environmentDelegate = nil
        let source = EncryptedMessageSource(
            plaintext: "/media/file.mp4",
            thumbPath: nil,
            fileKey: Data(repeating: 1, count: 32),
            kind: .video
        )

        let cachedURL = EncryptedRemoteDownloadService.shared.cachedFileURL(source: source)

        XCTAssertTrue(cachedURL.pathComponents.contains("anonymous"))
    }
}
