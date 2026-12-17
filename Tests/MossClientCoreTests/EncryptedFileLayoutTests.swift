//
//  EncryptedFileLayoutTests.swift
//  MossClientCore
//

import Foundation
import XCTest
@testable import MossClientCore

/// Verifies encrypted byte-range planning and incremental chunk parsing.
final class EncryptedFileLayoutTests: XCTestCase {
    /// Verifies that a contiguous chunk request maps to one exact encrypted
    /// byte range, including the header and each chunk's authentication tag.
    func testRangePlanMergesContiguousChunks() throws {
        let chunkSize = 1_048_576
        let header = FileCryptoHeader(
            chunkSize: UInt32(chunkSize),
            totalChunks: 10,
            originalSize: UInt64(10 * chunkSize),
            baseNonce: Data(repeating: 0x01, count: 12)
        )

        let plan = try EncryptedFileChunkRangePlan(
            header: header,
            chunkRange: 0...9
        )
        let encryptedChunkLength =
            chunkSize + FileChunkDecryptor.gcmTagSize

        XCTAssertEqual(
            plan.encryptedRange.lowerBound,
            FileCryptoHeader.size
        )
        XCTAssertEqual(
            plan.encryptedRange.upperBound,
            FileCryptoHeader.size
                + 10 * encryptedChunkLength
                - 1
        )
        XCTAssertEqual(
            plan.encryptedLength,
            10 * encryptedChunkLength
        )
        XCTAssertEqual(plan.chunks.map(\.index), Array(0...9))
        XCTAssertEqual(
            plan.chunks.map(\.encryptedLength),
            Array(repeating: encryptedChunkLength, count: 10)
        )
    }

    /// Verifies that range planning uses the remaining plaintext length for
    /// the final chunk instead of treating every chunk as full-sized.
    func testRangePlanUsesLastChunkPlaintextSize() throws {
        let header = FileCryptoHeader(
            chunkSize: 100,
            totalChunks: 3,
            originalSize: 250,
            baseNonce: Data(repeating: 0x02, count: 12)
        )

        let plan = try EncryptedFileChunkRangePlan(
            header: header,
            chunkRange: 1...2
        )

        XCTAssertEqual(plan.chunks.map(\.encryptedLength), [116, 66])
        XCTAssertEqual(plan.encryptedRange.lowerBound, 148)
        XCTAssertEqual(plan.encryptedRange.upperBound, 329)
        XCTAssertEqual(plan.encryptedLength, 182)
    }

    /// Verifies that incremental parsing emits only complete encrypted chunks,
    /// regardless of how incoming data is split across append calls.
    func testParserYieldsOnlyCompleteChunks() throws {
        let header = FileCryptoHeader(
            chunkSize: 4,
            totalChunks: 3,
            originalSize: 10,
            baseNonce: Data(repeating: 0x03, count: 12)
        )
        let plan = try EncryptedFileChunkRangePlan(
            header: header,
            chunkRange: 0...2
        )
        let parser = EncryptedFileChunkParser(plan: plan)
        let firstLength = plan.chunks[0].encryptedLength
        let secondLength = plan.chunks[1].encryptedLength
        let thirdLength = plan.chunks[2].encryptedLength

        XCTAssertTrue(
            try parser.append(
                Data(repeating: 0x11, count: firstLength - 1)
            ).isEmpty
        )

        let emittedFirstTwo = try parser.append(
            Data(repeating: 0x22, count: 1 + secondLength + 5)
        )
        XCTAssertEqual(emittedFirstTwo.map(\.chunkIndex), [0, 1])
        XCTAssertEqual(
            emittedFirstTwo.map { $0.data.count },
            [firstLength, secondLength]
        )

        let emittedLast = try parser.append(
            Data(repeating: 0x33, count: thirdLength - 5)
        )
        XCTAssertEqual(emittedLast.map(\.chunkIndex), [2])
        XCTAssertEqual(emittedLast.first?.data.count, thirdLength)
        XCTAssertNoThrow(try parser.finish())
    }

    /// Verifies that finishing a stream with an incomplete encrypted chunk
    /// reports the expected truncation error.
    func testParserRejectsPartialFinalChunk() throws {
        let header = FileCryptoHeader(
            chunkSize: 4,
            totalChunks: 1,
            originalSize: 4,
            baseNonce: Data(repeating: 0x04, count: 12)
        )
        let plan = try EncryptedFileChunkRangePlan(
            header: header,
            chunkRange: 0...0
        )
        let parser = EncryptedFileChunkParser(plan: plan)

        XCTAssertTrue(
            try parser.append(
                Data(repeating: 0x11, count: plan.encryptedLength - 1)
            ).isEmpty
        )
        XCTAssertThrowsError(try parser.finish()) { error in
            XCTAssertEqual(
                error as? FileCryptoError,
                .incompleteEncryptedChunkData
            )
        }
    }
}
