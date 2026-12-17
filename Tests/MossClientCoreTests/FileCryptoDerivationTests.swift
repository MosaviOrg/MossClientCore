//
//  FileCryptoDerivationTests.swift
//  MossClientCore
//

import CryptoKit
import Foundation
import XCTest
@testable import MossClientCore

/// Verifies deterministic, cross-platform file-crypto derivation rules.
final class FileCryptoDerivationTests: XCTestCase {
    private let emptySHA256 =
        "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"
    private let salt = MossClientCoreTestFixtures.derivationSalt

    /// Locks File ID, File Key, and base-nonce derivation to a fixed vector so
    /// other client implementations can reproduce the same values.
    func testDerivationMatchesFixedVector() throws {
        let fileID = try FileCryptoDerivation.deriveFileId(
            fileHash: emptySHA256,
            chunkSize: FileCryptoDerivation.defaultChunkSize,
            saltBytes: salt
        )
        let result = try FileCryptoDerivation.deriveFileKeyAndBaseNonce(
            fileHash: emptySHA256,
            chunkSize: FileCryptoDerivation.defaultChunkSize,
            saltBytes: salt
        )

        XCTAssertEqual(
            fileID,
            "50ec67ad8aa183e202bad04cc9822dcaa97f75d95b0ee81957a3cfdf0a90423d"
        )
        XCTAssertEqual(
            result.fileKey,
            data(hex: "be7095ba4022f718b9a77c92c768c95ae1b3e620ad5b505e687b969e64fdf526")
        )
        XCTAssertEqual(
            result.baseNonce,
            data(hex: "96c5026b01a041693fa4877c")
        )
    }

    /// Verifies that a chunk index is encoded by XORing its bytes into the last
    /// four bytes of the base nonce.
    func testChunkNonceXorsIndexIntoLastFourBytes() throws {
        let baseNonce = Data((0...11).map(UInt8.init))
        let nonce = try FileCryptoDerivation.deriveChunkNonce(
            baseNonce: baseNonce,
            chunkIndex: 0x0102_0304
        )

        XCTAssertEqual(
            nonce.withUnsafeBytes { Data($0) },
            Data([0, 1, 2, 3, 4, 5, 6, 7, 9, 11, 9, 15])
        )
    }

    /// Verifies that malformed hashes and unavailable salt retain their
    /// established public error semantics.
    func testInvalidInputsKeepExistingErrors() {
        XCTAssertThrowsError(
            try FileCryptoDerivation.deriveFileId(
                fileHash: "abc",
                chunkSize: FileCryptoDerivation.defaultChunkSize,
                saltBytes: salt
            )
        ) { error in
            guard case .invalidFileHash = error as? FileCryptoError else {
                return XCTFail("Unexpected error: \(error)")
            }
        }

        XCTAssertThrowsError(
            try FileCryptoDerivation.deriveFileId(
                fileHash: emptySHA256,
                chunkSize: FileCryptoDerivation.defaultChunkSize,
                saltBytes: Data(repeating: 0, count: 31)
            )
        ) { error in
            guard case .saltUnavailable = error as? FileCryptoError else {
                return XCTFail("Unexpected error: \(error)")
            }
        }
    }

    /// Verifies that chunk size and salt remain independent derivation inputs.
    func testDerivationChangesWhenInputsChange() throws {
        let alternateSalt = Data(
            repeating: 0x22,
            count: FileCryptoConstants.derivationSaltSize
        )
        let defaultFileID = try FileCryptoDerivation.deriveFileId(
            fileHash: emptySHA256,
            chunkSize: FileCryptoDerivation.defaultChunkSize,
            saltBytes: salt
        )
        let alternateChunkFileID = try FileCryptoDerivation.deriveFileId(
            fileHash: emptySHA256,
            chunkSize: 1_048_576,
            saltBytes: salt
        )
        let alternateSaltFileID = try FileCryptoDerivation.deriveFileId(
            fileHash: emptySHA256,
            chunkSize: FileCryptoDerivation.defaultChunkSize,
            saltBytes: alternateSalt
        )
        let defaultMaterial = try FileCryptoDerivation.deriveFileKeyAndBaseNonce(
            fileHash: emptySHA256,
            chunkSize: FileCryptoDerivation.defaultChunkSize,
            saltBytes: salt
        )
        let alternateMaterial = try FileCryptoDerivation.deriveFileKeyAndBaseNonce(
            fileHash: emptySHA256,
            chunkSize: FileCryptoDerivation.defaultChunkSize,
            saltBytes: alternateSalt
        )

        XCTAssertNotEqual(defaultFileID, alternateChunkFileID)
        XCTAssertNotEqual(defaultFileID, alternateSaltFileID)
        XCTAssertNotEqual(defaultMaterial.fileKey, alternateMaterial.fileKey)
        XCTAssertNotEqual(defaultMaterial.baseNonce, alternateMaterial.baseNonce)
    }

    private func data(hex: String) -> Data {
        Data(
            stride(from: 0, to: hex.count, by: 2).compactMap { offset in
                let start = hex.index(hex.startIndex, offsetBy: offset)
                let end = hex.index(start, offsetBy: 2)
                return UInt8(hex[start..<end], radix: 16)
            }
        )
    }
}
