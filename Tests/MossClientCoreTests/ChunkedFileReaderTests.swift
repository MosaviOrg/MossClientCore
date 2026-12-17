//
//  ChunkedFileReaderTests.swift
//  MossClientCoreTests
//

import Foundation
import XCTest
@testable import MossClientCore

/// Verifies sequential and resumable reads using synthetic file data.
final class ChunkedFileReaderTests: XCTestCase {
    private var temporaryDirectory: URL!
    private var sourceURL: URL!
    private var sourceData: Data!

    override func setUpWithError() throws {
        temporaryDirectory = MossClientCoreTestFixtures.temporaryDirectory(
            named: "ChunkedFileReaderTests"
        )
        try FileManager.default.createDirectory(
            at: temporaryDirectory,
            withIntermediateDirectories: true
        )
        sourceData = Data(
            (0..<1_000).map { UInt8(truncatingIfNeeded: $0) }
        )
        sourceURL = temporaryDirectory.appendingPathComponent("source")
        try sourceData.write(to: sourceURL)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: temporaryDirectory)
        temporaryDirectory = nil
        sourceURL = nil
        sourceData = nil
    }

    func testOpenFileCalculatesChunkCount() throws {
        let reader = ChunkedFileReader(chunkSize: 100)

        XCTAssertEqual(reader.chunkedCount, 0)
        try reader.openFile(fileURL: sourceURL)
        XCTAssertEqual(reader.chunkedCount, 10)
    }

    func testOpenFileRejectsMissingFile() {
        let reader = ChunkedFileReader(chunkSize: 100)
        let missingURL = temporaryDirectory.appendingPathComponent("missing")

        XCTAssertThrowsError(try reader.openFile(fileURL: missingURL)) { error in
            XCTAssertEqual(error as? ChunkedFileReaderError, .fileNotFound)
        }
    }

    func testResumedReadSkipsCompletedIndexes() throws {
        let reader = ChunkedFileReader(chunkSize: 100)
        try reader.openFile(fileURL: sourceURL, readPosition: [0, 1, 2])

        XCTAssertEqual(try reader.nextChunk()?.index, 3)
    }

    func testSequentialReadReassemblesSourceData() throws {
        let reader = ChunkedFileReader(chunkSize: 100)
        try reader.openFile(fileURL: sourceURL)

        var chunks: [FileChunkInfo] = []
        while let chunk = try reader.nextChunk() {
            chunks.append(chunk)
        }

        XCTAssertEqual(chunks.map(\.index), Array(0..<10))
        XCTAssertEqual(chunks.map(\.data.count), Array(repeating: 100, count: 10))
        XCTAssertEqual(chunks.reduce(into: Data()) { $0.append($1.data) }, sourceData)
    }

    func testLastChunkUsesRemainingByteCount() throws {
        let partialData = Data(
            (0..<950).map { UInt8(truncatingIfNeeded: $0) }
        )
        let partialURL = temporaryDirectory.appendingPathComponent("partial")
        try partialData.write(to: partialURL)
        let reader = ChunkedFileReader(chunkSize: 100)
        try reader.openFile(fileURL: partialURL)

        var chunkSizes: [Int] = []
        while let chunk = try reader.nextChunk() {
            chunkSizes.append(chunk.data.count)
        }

        XCTAssertEqual(chunkSizes, Array(repeating: 100, count: 9) + [50])
    }

    func testReadingRequiresAnOpenFile() {
        let reader = ChunkedFileReader(chunkSize: 100)

        XCTAssertThrowsError(try reader.nextChunk()) { error in
            XCTAssertEqual(error as? ChunkedFileReaderError, .fileNotOpened)
        }
    }

    func testEndOfFileCloseAndReopenBehavior() throws {
        let reader = ChunkedFileReader(chunkSize: 1_000)
        try reader.openFile(fileURL: sourceURL)

        XCTAssertEqual(try reader.nextChunk()?.index, 0)
        XCTAssertNil(try reader.nextChunk())

        reader.closeFile()
        XCTAssertThrowsError(try reader.nextChunk()) { error in
            XCTAssertEqual(error as? ChunkedFileReaderError, .fileNotOpened)
        }

        try reader.openFile(fileURL: sourceURL)
        XCTAssertEqual(try reader.nextChunk()?.index, 0)
    }

    func testChunkCountsAcrossBoundaryConditions() throws {
        let reader = ChunkedFileReader(chunkSize: 100)
        try reader.openFile(fileURL: sourceURL)
        XCTAssertEqual(reader.chunkedCount, 10)

        let remainderReader = ChunkedFileReader(chunkSize: 300)
        try remainderReader.openFile(fileURL: sourceURL)
        XCTAssertEqual(remainderReader.chunkedCount, 4)

        let oversizedReader = ChunkedFileReader(chunkSize: 2_000)
        try oversizedReader.openFile(fileURL: sourceURL)
        XCTAssertEqual(oversizedReader.chunkedCount, 1)
    }
}
