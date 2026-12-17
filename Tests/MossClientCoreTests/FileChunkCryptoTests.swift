//
//  FileChunkCryptoTests.swift
//  MossClientCore
//

import Foundation
import XCTest
@testable import MossClientCore

/// Verifies chunked file encryption, decryption, and file-reader behavior.
final class FileChunkCryptoTests: XCTestCase {
    private var temporaryDirectory: URL!

    override func setUpWithError() throws {
        temporaryDirectory =
            MossClientCoreTestFixtures.temporaryDirectory(
                named: "FileChunkCryptoTests"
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

    /// Verifies the complete streaming file round trip, including progress,
    /// encrypted sizing, content recovery, and original-file hash recovery.
    func testStreamingFileRoundTrip() throws {
        let sourceData = Data(
            (0..<2_500).map { UInt8(truncatingIfNeeded: $0) }
        )
        let sourceURL = temporaryDirectory.appendingPathComponent("source")
        let encryptedURL =
            temporaryDirectory.appendingPathComponent("encrypted")
        let decryptedURL =
            temporaryDirectory.appendingPathComponent("decrypted")
        try sourceData.write(to: sourceURL)

        let encryptor = FileChunkEncryptor(chunkSize: 1_000)
        var encryptionProgress: [Int] = []
        let encrypted = try encryptor.encryptFile(
            sourceURL: sourceURL,
            destinationURL: encryptedURL,
            saltBytes: MossClientCoreTestFixtures.derivationSalt
        ) { completed, total in
            XCTAssertEqual(total, 3)
            encryptionProgress.append(completed)
        }

        XCTAssertEqual(encryptionProgress, [0, 1, 2])
        XCTAssertEqual(encrypted.header.totalChunks, 3)
        XCTAssertEqual(encrypted.encryptedFileSize, 2_580)

        var decryptionProgress: [Int] = []
        let decrypted = try FileChunkDecryptor().decryptFile(
            sourceURL: encryptedURL,
            destinationURL: decryptedURL,
            fileKey: encrypted.fileKey,
            verifyHash: true
        ) { completed, total in
            XCTAssertEqual(total, 3)
            decryptionProgress.append(completed)
        }

        XCTAssertEqual(decryptionProgress, [0, 1, 2])
        XCTAssertEqual(try Data(contentsOf: decryptedURL), sourceData)
        XCTAssertEqual(
            decrypted.originalFileHash,
            encrypted.originalFileHash
        )
        XCTAssertEqual(
            try FileChunkDecryptor().decryptData(
                Data(contentsOf: encryptedURL),
                fileKey: encrypted.fileKey
            ),
            sourceData
        )
    }

    /// Verifies that AES-GCM authentication rejects a chunk decrypted with a
    /// different File Key.
    func testChunkAuthenticationRejectsWrongKey() throws {
        let encryptor = FileChunkEncryptor()
        let decryptor = FileChunkDecryptor()
        let fileKey = MossClientCoreTestFixtures.fileKey
        let baseNonce = MossClientCoreTestFixtures.baseNonce
        let encrypted = try encryptor.encryptChunk(
            plaintext: Data("secret".utf8),
            fileKey: fileKey,
            baseNonce: baseNonce,
            chunkIndex: 7
        )

        XCTAssertThrowsError(
            try decryptor.decryptChunk(
                encryptedData: encrypted.combined,
                fileKey: MossClientCoreTestFixtures.wrongFileKey,
                baseNonce: baseNonce,
                chunkIndex: 7
            )
        ) { error in
            XCTAssertEqual(
                error as? FileCryptoError,
                .authenticationFailed
            )
        }
    }

    /// Verifies that encryption preparation preserves an explicit File Key
    /// and calculates the expected header, chunk count, and encrypted size.
    func testPreparationIncludesLayoutAndFileKeyOverride() throws {
        let sourceURL = temporaryDirectory.appendingPathComponent("prepared")
        try Data(repeating: 0x42, count: 250).write(to: sourceURL)
        let fileKeyOverride = MossClientCoreTestFixtures.fileKey

        let prepared = try FileChunkEncryptor(
            chunkSize: 100
        ).prepareEncryption(
            fileURL: sourceURL,
            saltBytes: MossClientCoreTestFixtures.derivationSalt,
            fileKeyOverride: fileKeyOverride
        )

        XCTAssertEqual(prepared.fileKey, fileKeyOverride)
        XCTAssertEqual(prepared.totalChunks, 3)
        XCTAssertEqual(prepared.encryptedFileSize, 330)
        XCTAssertEqual(prepared.header.chunkSize, 100)
        XCTAssertEqual(prepared.header.totalChunks, 3)
        XCTAssertEqual(prepared.header.originalSize, 250)
        XCTAssertEqual(prepared.header.baseNonce, prepared.baseNonce)
    }

    /// Verifies that encryption preparation rejects chunk sizes that cannot
    /// be represented by the version-one encrypted-file header.
    func testPreparationRejectsInvalidChunkSize() throws {
        let sourceURL =
            temporaryDirectory.appendingPathComponent("invalid-chunk-size")
        try Data([0x42]).write(to: sourceURL)

        for chunkSize in [UInt64(0), UInt64(UInt32.max) + 1] {
            XCTAssertThrowsError(
                try FileChunkEncryptor(
                    chunkSize: chunkSize
                ).prepareEncryption(
                    fileURL: sourceURL,
                    saltBytes: MossClientCoreTestFixtures.derivationSalt
                )
            ) { error in
                XCTAssertEqual(
                    error as? FileCryptoError,
                    .invalidChunkSize
                )
            }
        }
    }

    /// Verifies that an explicitly supplied File Key must remain a 32-byte
    /// AES-256 key.
    func testPreparationRejectsInvalidFileKeyOverride() throws {
        let sourceURL =
            temporaryDirectory.appendingPathComponent("invalid-file-key")
        try Data([0x42]).write(to: sourceURL)

        XCTAssertThrowsError(
            try FileChunkEncryptor().prepareEncryption(
                fileURL: sourceURL,
                saltBytes: MossClientCoreTestFixtures.derivationSalt,
                fileKeyOverride: Data(repeating: 0x11, count: 16)
            )
        ) { error in
            XCTAssertEqual(
                error as? FileCryptoError,
                .encryptionFailed("fileKey must be 32 bytes")
            )
        }
    }

    /// Verifies that the same file, salt, and chunk size produce identical
    /// identifiers, key material, and encrypted bytes.
    func testFileEncryptionIsDeterministic() throws {
        let sourceURL =
            temporaryDirectory.appendingPathComponent("deterministic")
        let firstEncryptedURL =
            temporaryDirectory.appendingPathComponent("encrypted-first")
        let secondEncryptedURL =
            temporaryDirectory.appendingPathComponent("encrypted-second")
        try Data((0..<250).map(UInt8.init)).write(to: sourceURL)
        let encryptor = FileChunkEncryptor(chunkSize: 100)
        let salt = MossClientCoreTestFixtures.derivationSalt

        let first = try encryptor.encryptFile(
            sourceURL: sourceURL,
            destinationURL: firstEncryptedURL,
            saltBytes: salt
        )
        let second = try encryptor.encryptFile(
            sourceURL: sourceURL,
            destinationURL: secondEncryptedURL,
            saltBytes: salt
        )

        XCTAssertEqual(first.fileId, second.fileId)
        XCTAssertEqual(first.fileKey, second.fileKey)
        XCTAssertEqual(
            try Data(contentsOf: firstEncryptedURL),
            try Data(contentsOf: secondEncryptedURL)
        )
    }

    /// Verifies that indexed reads do not break the reader's existing
    /// sequential cursor and end-of-file behavior.
    func testChunkedFileReaderKeepsIndexedReadBehavior() throws {
        let sourceURL = temporaryDirectory.appendingPathComponent("chunks")
        try Data([0, 1, 2, 3, 4]).write(to: sourceURL)
        let reader = ChunkedFileReader(chunkSize: 2)
        try reader.openFile(fileURL: sourceURL)

        XCTAssertEqual(reader.chunkedCount, 3)
        XCTAssertEqual(try reader.readChunk(at: 1).data, Data([2, 3]))
        XCTAssertEqual(try reader.nextChunk()?.index, 0)
        XCTAssertEqual(try reader.nextChunk()?.index, 2)
        XCTAssertNil(try reader.nextChunk())
    }
}
