//
//  FileCryptoHeaderTests.swift
//  MossClientCore
//

import Foundation
import XCTest
@testable import MossClientCore

/// Verifies the stable binary format used by encrypted-file headers.
final class FileCryptoHeaderTests: XCTestCase {
    /// Locks the version-one header to its exact byte layout and verifies that
    /// decoding reconstructs the original header.
    func testHeaderUsesStableVersionOneLayout() throws {
        let header = FileCryptoHeader(
            chunkSize: 5_242_880,
            totalChunks: 3,
            originalSize: 10_485_761,
            baseNonce: Data((0...11).map(UInt8.init))
        )

        let encoded = header.toData()

        XCTAssertEqual(encoded.count, FileCryptoHeader.size)
        XCTAssertEqual(
            encoded,
            data(
                hex: "0100500000000000030000000000a00001000102030405060708090a0b000000"
            )
        )
        XCTAssertEqual(try FileCryptoHeader(data: encoded), header)
    }

    /// Verifies that truncated headers and unsupported format versions return
    /// their expected errors.
    func testHeaderRejectsInvalidSizeAndVersion() {
        XCTAssertThrowsError(
            try FileCryptoHeader(data: Data(repeating: 0, count: 31))
        ) { error in
            XCTAssertEqual(error as? FileCryptoError, .invalidHeader)
        }

        var unsupportedVersion = Data(repeating: 0, count: 32)
        unsupportedVersion[0] = 2
        XCTAssertThrowsError(
            try FileCryptoHeader(data: unsupportedVersion)
        ) { error in
            XCTAssertEqual(
                error as? FileCryptoError,
                .headerVersionMismatch(expected: 1, actual: 2)
            )
        }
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
