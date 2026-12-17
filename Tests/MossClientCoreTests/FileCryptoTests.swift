//
//  FileCryptoTests.swift
//  MossClientCoreTests
//

import Foundation
import XCTest
@testable import MossClientCore

/// Covers file-crypto behavior not exercised by the focused component tests.
final class FileCryptoTests: XCTestCase {
    private var temporaryDirectory: URL!

    override func setUpWithError() throws {
        temporaryDirectory = MossClientCoreTestFixtures.temporaryDirectory(
            named: "FileCryptoTests"
        )
        try FileManager.default.createDirectory(
            at: temporaryDirectory,
            withIntermediateDirectories: true
        )
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: temporaryDirectory)
        temporaryDirectory = nil
    }

    /// Verifies single-chunk sizing, header parsing, and plaintext recovery.
    func testSingleChunkFileRoundTripAndHeaderParsing() throws {
        let sourceData = Data(
            (0..<500).map { UInt8(truncatingIfNeeded: $0) }
        )
        let sourceURL = temporaryDirectory.appendingPathComponent("source")
        let encryptedURL = temporaryDirectory.appendingPathComponent("encrypted")
        let decryptedURL = temporaryDirectory.appendingPathComponent("decrypted")
        try sourceData.write(to: sourceURL)

        let encrypted = try FileChunkEncryptor(chunkSize: 1_000).encryptFile(
            sourceURL: sourceURL,
            destinationURL: encryptedURL,
            saltBytes: MossClientCoreTestFixtures.derivationSalt
        )

        XCTAssertEqual(encrypted.header.totalChunks, 1)
        XCTAssertEqual(encrypted.header.originalSize, 500)
        XCTAssertEqual(encrypted.encryptedFileSize, 548)

        let decryptor = FileChunkDecryptor()
        XCTAssertEqual(
            try decryptor.parseHeader(fileURL: encryptedURL),
            encrypted.header
        )
        let encryptedData = try Data(contentsOf: encryptedURL)
        XCTAssertEqual(
            try decryptor.parseHeader(data: encryptedData),
            encrypted.header
        )

        _ = try decryptor.decryptFile(
            sourceURL: encryptedURL,
            destinationURL: decryptedURL,
            fileKey: encrypted.fileKey
        )
        XCTAssertEqual(try Data(contentsOf: decryptedURL), sourceData)
    }

    /// Verifies chunk metadata, combined decryption, and nonce authentication.
    func testChunkRoundTripRejectsMismatchedIndex() throws {
        let plaintext = Data("synthetic-chunk".utf8)
        let fileKey = MossClientCoreTestFixtures.fileKey
        let baseNonce = MossClientCoreTestFixtures.baseNonce
        let encrypted = try FileChunkEncryptor().encryptChunk(
            plaintext: plaintext,
            fileKey: fileKey,
            baseNonce: baseNonce,
            chunkIndex: 0
        )

        XCTAssertEqual(encrypted.chunkIndex, 0)
        XCTAssertEqual(encrypted.tag.count, FileChunkDecryptor.gcmTagSize)
        XCTAssertEqual(encrypted.ciphertext.count, plaintext.count)
        XCTAssertNotEqual(encrypted.ciphertext, plaintext)

        let decryptor = FileChunkDecryptor()
        XCTAssertEqual(
            try decryptor.decryptChunk(
                encryptedData: encrypted.combined,
                fileKey: fileKey,
                baseNonce: baseNonce,
                chunkIndex: 0
            ).plaintext,
            plaintext
        )
        XCTAssertThrowsError(
            try decryptor.decryptChunk(
                encryptedData: encrypted.combined,
                fileKey: fileKey,
                baseNonce: baseNonce,
                chunkIndex: 1
            )
        ) { error in
            XCTAssertEqual(error as? FileCryptoError, .authenticationFailed)
        }
    }

    /// Verifies a file whose size is an exact multiple of the chunk size.
    func testExactChunkBoundaryRoundTrip() throws {
        let sourceData = Data(
            (0..<3_000).map { UInt8(truncatingIfNeeded: $0) }
        )
        let sourceURL = temporaryDirectory.appendingPathComponent("exact-source")
        let encryptedURL = temporaryDirectory.appendingPathComponent("exact-encrypted")
        let decryptedURL = temporaryDirectory.appendingPathComponent("exact-decrypted")
        try sourceData.write(to: sourceURL)

        let encrypted = try FileChunkEncryptor(chunkSize: 1_000).encryptFile(
            sourceURL: sourceURL,
            destinationURL: encryptedURL,
            saltBytes: MossClientCoreTestFixtures.derivationSalt
        )

        XCTAssertEqual(encrypted.header.totalChunks, 3)
        XCTAssertEqual(encrypted.encryptedFileSize, 3_080)

        _ = try FileChunkDecryptor().decryptFile(
            sourceURL: encryptedURL,
            destinationURL: decryptedURL,
            fileKey: encrypted.fileKey
        )
        XCTAssertEqual(try Data(contentsOf: decryptedURL), sourceData)
    }
}
