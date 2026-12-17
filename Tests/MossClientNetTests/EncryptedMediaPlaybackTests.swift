//
//  EncryptedMediaPlaybackTests.swift
//  MossClientNetTests
//

import Foundation
@testable import MossClientNet
import XCTest

final class EncryptedMediaPlaybackTests: XCTestCase {
    func testLoadingContextSlicesRequestedBytesAcrossChunks() {
        var context = EncryptedMediaLoadingRequestContext(startOffset: 3, requestedLength: 4)

        let first = context.responseSlice(
            from: Data([0, 1, 2, 3, 4]),
            chunkIndex: 0,
            chunkSize: 5
        )
        context.advance(by: first.count)
        let second = context.responseSlice(
            from: Data([5, 6, 7, 8, 9]),
            chunkIndex: 1,
            chunkSize: 5
        )
        context.advance(by: second.count)

        XCTAssertEqual(first, Data([3, 4]))
        XCTAssertEqual(second, Data([5, 6]))
        XCTAssertTrue(context.isComplete)
    }

    func testChunkCacheEvictsLeastRecentlyUsedChunk() {
        let cache = EncryptedMediaChunkCache(maxPlaintextBytes: 4)
        cache.storeChunk(Data([0, 1]), at: 0)
        cache.storeChunk(Data([2, 3]), at: 1)
        XCTAssertNotNil(cache.cachedChunk(at: 0))

        cache.storeChunk(Data([4, 5]), at: 2)

        XCTAssertNotNil(cache.cachedChunk(at: 0))
        XCTAssertNil(cache.cachedChunk(at: 1))
        XCTAssertNotNil(cache.cachedChunk(at: 2))
    }
}
