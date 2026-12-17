//
//  FileChunkDecryptorHardeningTests.swift
//  MossClientCore
//
//  SEC-170: the v1 header is not authenticated, so the decryptor must check
//  the header against itself and against the real ciphertext length.
//

import Foundation
import XCTest
@testable import MossClientCore

final class FileChunkDecryptorHardeningTests: XCTestCase {
    private var temporaryDirectory: URL!
    private let chunkSize: UInt64 = 100
    private let sourceData = Data((0..<250).map { UInt8(truncatingIfNeeded: $0) })

    override func setUpWithError() throws {
        temporaryDirectory = MossClientCoreTestFixtures.temporaryDirectory(
            named: "FileChunkDecryptorHardeningTests"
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

    // MARK: - Helpers

    private func encryptSource() throws -> (FileEncryptionResult, Data) {
        let sourceURL = temporaryDirectory.appendingPathComponent("source")
        let encryptedURL = temporaryDirectory.appendingPathComponent("encrypted")
        try sourceData.write(to: sourceURL)
        let result = try FileChunkEncryptor(chunkSize: chunkSize).encryptFile(
            sourceURL: sourceURL,
            destinationURL: encryptedURL,
            saltBytes: MossClientCoreTestFixtures.derivationSalt
        )
        return (result, try Data(contentsOf: encryptedURL))
    }

    private func header(
        totalChunks: UInt32,
        originalSize: UInt64,
        chunkSize: UInt32 = 100,
        baseNonce: Data
    ) -> Data {
        FileCryptoHeader(
            chunkSize: chunkSize,
            totalChunks: totalChunks,
            originalSize: originalSize,
            baseNonce: baseNonce
        ).toData()
    }

    private func write(_ data: Data, name: String) throws -> URL {
        let url = temporaryDirectory.appendingPathComponent(name)
        try data.write(to: url)
        return url
    }

    private func assertBothPathsThrow(
        _ encrypted: Data,
        fileKey: Data,
        expectedFileHash: String? = nil,
        file: StaticString = #filePath,
        line: UInt = #line,
        _ check: (FileCryptoError?) -> Void
    ) throws {
        let sourceURL = try write(encrypted, name: "tampered")
        let destinationURL = temporaryDirectory.appendingPathComponent("out")
        XCTAssertThrowsError(
            try FileChunkDecryptor().decryptFile(
                sourceURL: sourceURL,
                destinationURL: destinationURL,
                fileKey: fileKey,
                expectedFileHash: expectedFileHash
            ),
            file: file, line: line
        ) { check($0 as? FileCryptoError) }
        XCTAssertFalse(
            FileManager.default.fileExists(atPath: destinationURL.path),
            "partial plaintext must be removed on failure",
            file: file, line: line
        )
        XCTAssertThrowsError(
            try FileChunkDecryptor().decryptData(
                encrypted,
                fileKey: fileKey,
                expectedFileHash: expectedFileHash
            ),
            file: file, line: line
        ) { check($0 as? FileCryptoError) }
    }

    // MARK: - Length checks

    func testRejectsTruncationWithoutHeaderRewrite() throws {
        let (result, encrypted) = try encryptSource()
        // Drop the whole last chunk (50 + 16 bytes) but keep the header.
        let truncated = Data(encrypted.prefix(encrypted.count - 66))
        try assertBothPathsThrow(truncated, fileKey: result.fileKey) {
            XCTAssertEqual($0, .encryptedSizeMismatch(expected: 330, actual: 264))
        }
    }

    func testRejectsTrailingBytes() throws {
        let (result, encrypted) = try encryptSource()
        try assertBothPathsThrow(
            encrypted + Data([0x00]),
            fileKey: result.fileKey
        ) {
            XCTAssertEqual($0, .encryptedSizeMismatch(expected: 330, actual: 331))
        }
    }

    func testRejectsInconsistentTotalChunks() throws {
        let (result, encrypted) = try encryptSource()
        // Claim two chunks while still declaring 250 bytes.
        let tampered = header(
            totalChunks: 2,
            originalSize: 250,
            baseNonce: result.header.baseNonce
        ) + encrypted.dropFirst(FileCryptoHeader.size).prefix(232)
        try assertBothPathsThrow(Data(tampered), fileKey: result.fileKey) {
            XCTAssertEqual($0, .invalidHeader)
        }
    }

    func testHugeOriginalSizeIsRejectedBeforeAllocating() throws {
        let (result, encrypted) = try encryptSource()
        let chunks = UInt32.max
        let tampered = header(
            totalChunks: chunks,
            originalSize: UInt64(chunks) * 100,
            baseNonce: result.header.baseNonce
        ) + encrypted.dropFirst(FileCryptoHeader.size)
        try assertBothPathsThrow(Data(tampered), fileKey: result.fileKey) {
            guard case .encryptedSizeMismatch = $0 else {
                return XCTFail("unexpected error \(String(describing: $0))")
            }
        }
    }

    func testOriginalSizeBeyondIntMaxIsInvalidHeader() throws {
        let fileKey = MossClientCoreTestFixtures.fileKey
        let baseNonce = MossClientCoreTestFixtures.baseNonce
        let headerValue = FileCryptoHeader(
            chunkSize: UInt32.max,
            totalChunks: UInt32.max,
            originalSize: UInt64.max - 1,
            baseNonce: baseNonce
        )
        XCTAssertThrowsError(try headerValue.validatedEncryptedFileSize()) {
            XCTAssertEqual($0 as? FileCryptoError, .invalidHeader)
        }
        XCTAssertThrowsError(
            try FileChunkDecryptor().decryptData(
                headerValue.toData() + Data(repeating: 0, count: 16),
                fileKey: fileKey
            )
        ) {
            XCTAssertEqual($0 as? FileCryptoError, .invalidHeader)
        }
        XCTAssertThrowsError(
            try EncryptedFileChunkRangePlan(header: headerValue, chunkRange: 0...0)
        ) {
            XCTAssertEqual($0 as? FileCryptoError, .invalidChunkRange)
        }
    }

    func testZeroChunkSizeIsInvalidHeader() throws {
        let headerValue = FileCryptoHeader(
            chunkSize: 0,
            totalChunks: 1,
            originalSize: 10,
            baseNonce: MossClientCoreTestFixtures.baseNonce
        )
        XCTAssertThrowsError(try headerValue.validatedEncryptedFileSize()) {
            XCTAssertEqual($0 as? FileCryptoError, .invalidHeader)
        }
    }

    // MARK: - Hash check

    func testChunkBoundaryTruncationNeedsExpectedFileHash() throws {
        let (result, encrypted) = try encryptSource()
        // Rewrite the header consistently and drop the last chunk. Without an
        // authenticated header this still opens chunk by chunk (v1 residual).
        let truncated = Data(
            header(
                totalChunks: 2,
                originalSize: 200,
                baseNonce: result.header.baseNonce
            ) + encrypted.dropFirst(FileCryptoHeader.size).prefix(232)
        )
        XCTAssertEqual(
            try FileChunkDecryptor().decryptData(truncated, fileKey: result.fileKey),
            sourceData.prefix(200)
        )

        try assertBothPathsThrow(
            truncated,
            fileKey: result.fileKey,
            expectedFileHash: result.originalFileHash
        ) {
            XCTAssertEqual($0, .fileHashMismatch)
        }
    }

    func testExpectedFileHashAcceptsIntactFile() throws {
        let (result, encrypted) = try encryptSource()
        let sourceURL = try write(encrypted, name: "intact")
        let destinationURL = temporaryDirectory.appendingPathComponent("plain")

        let decrypted = try FileChunkDecryptor().decryptFile(
            sourceURL: sourceURL,
            destinationURL: destinationURL,
            fileKey: result.fileKey,
            expectedFileHash: result.originalFileHash
        )
        XCTAssertEqual(decrypted.originalFileHash, result.originalFileHash)
        XCTAssertEqual(try Data(contentsOf: destinationURL), sourceData)
        XCTAssertEqual(
            try FileChunkDecryptor().decryptData(
                encrypted,
                fileKey: result.fileKey,
                expectedFileHash: result.originalFileHash
            ),
            sourceData
        )
    }

    func testMalformedExpectedFileHashIsRejected() throws {
        let (result, encrypted) = try encryptSource()
        XCTAssertThrowsError(
            try FileChunkDecryptor().decryptData(
                encrypted,
                fileKey: result.fileKey,
                expectedFileHash: "abc"
            )
        ) {
            guard case .invalidFileHash = $0 as? FileCryptoError else {
                return XCTFail("unexpected error \($0)")
            }
        }
    }

    // MARK: - Compatibility

    func testEmptyFileFromIOSAndAndroidBothDecrypt() throws {
        let fileKey = MossClientCoreTestFixtures.fileKey
        let baseNonce = MossClientCoreTestFixtures.baseNonce

        // iOS writes zero chunks for an empty file.
        let iosEmpty = header(totalChunks: 0, originalSize: 0, baseNonce: baseNonce)
        // Android writes one empty GCM chunk.
        let emptyChunk = try FileChunkEncryptor().encryptChunk(
            plaintext: Data(),
            fileKey: fileKey,
            baseNonce: baseNonce,
            chunkIndex: 0
        )
        let androidEmpty =
            header(totalChunks: 1, originalSize: 0, baseNonce: baseNonce)
            + emptyChunk.combined

        for (name, encrypted) in [("ios", iosEmpty), ("android", androidEmpty)] {
            XCTAssertEqual(
                try FileChunkDecryptor().decryptData(encrypted, fileKey: fileKey),
                Data(),
                name
            )
            let destinationURL = temporaryDirectory.appendingPathComponent("\(name)-out")
            _ = try FileChunkDecryptor().decryptFile(
                sourceURL: try write(encrypted, name: name),
                destinationURL: destinationURL,
                fileKey: fileKey
            )
            XCTAssertEqual(try Data(contentsOf: destinationURL), Data(), name)
        }
    }

    func testChunkShorterThanTagIsRejected() throws {
        XCTAssertThrowsError(
            try FileChunkDecryptor().decryptChunk(
                encryptedData: Data(repeating: 0, count: 15),
                fileKey: MossClientCoreTestFixtures.fileKey,
                baseNonce: MossClientCoreTestFixtures.baseNonce,
                chunkIndex: 0
            )
        ) {
            XCTAssertEqual(
                $0 as? FileCryptoError,
                .decryptionFailed("encryptedData too short")
            )
        }
    }

    func testDecryptDataAcceptsSliceWithNonZeroStartIndex() throws {
        let (result, encrypted) = try encryptSource()
        let slice = (Data([0xAA, 0xBB]) + encrypted).dropFirst(2)
        XCTAssertNotEqual(slice.startIndex, 0)
        XCTAssertEqual(
            try FileChunkDecryptor().decryptData(slice, fileKey: result.fileKey),
            sourceData
        )
    }
}
