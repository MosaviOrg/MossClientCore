//
//  MultipartUploadPlanTests.swift
//  MossClientNetTests
//

import Foundation
import MossClientCore
@testable import MossClientNet
import XCTest

final class MultipartUploadPlanTests: XCTestCase {
    func testEncryptedMultipartPlanAggregatesCryptoChunks() {
        let preparation = FileEncryptionPrepareResult(
            originalFileHash: "hash",
            fileId: "file",
            fileKey: Data(repeating: 1, count: FileCryptoConstants.fileKeySize),
            baseNonce: Data(repeating: 2, count: FileCryptoConstants.baseNonceSize),
            originalSize: 11,
            totalChunks: 3,
            chunkSize: 4
        )

        let plans = EncryptedMultipartPlanBuilder(uploadPartSize: 8)
            .buildPlans(prepareResult: preparation)

        XCTAssertEqual(plans.count, 2)
        XCTAssertEqual(plans[0].partNumber, 1)
        XCTAssertEqual(plans[0].chunkRange, 0...1)
        XCTAssertTrue(plans[0].includesHeader)
        XCTAssertEqual(
            plans[0].estimatedSize,
            UInt64(FileCryptoHeader.size + 8 + 2 * FileCryptoConstants.gcmTagSize)
        )
        XCTAssertEqual(plans[1].chunkRange, 2...2)
        XCTAssertFalse(plans[1].includesHeader)
        XCTAssertEqual(
            plans[1].estimatedSize,
            UInt64(3 + FileCryptoConstants.gcmTagSize)
        )
    }

    func testEncryptedMultipartPlanKeepsHeaderForEmptyFile() {
        let preparation = FileEncryptionPrepareResult(
            originalFileHash: "hash",
            fileId: "file",
            fileKey: Data(repeating: 1, count: FileCryptoConstants.fileKeySize),
            baseNonce: Data(repeating: 2, count: FileCryptoConstants.baseNonceSize),
            originalSize: 0,
            totalChunks: 0,
            chunkSize: 5
        )

        let plans = EncryptedMultipartPlanBuilder(uploadPartSize: 5)
            .buildPlans(prepareResult: preparation)

        XCTAssertEqual(plans.count, 1)
        XCTAssertNil(plans[0].chunkRange)
        XCTAssertTrue(plans[0].includesHeader)
        XCTAssertEqual(plans[0].estimatedSize, UInt64(FileCryptoHeader.size))
    }

    func testPlainMultipartPlanIncludesEmptyFilePart() {
        let plans = PlainMultipartPlanBuilder(uploadPartSize: 5).buildPlans(fileSize: 0)

        XCTAssertEqual(plans.count, 1)
        XCTAssertEqual(plans[0].partNumber, 1)
        XCTAssertEqual(plans[0].offset, 0)
        XCTAssertEqual(plans[0].length, 0)
    }
}
