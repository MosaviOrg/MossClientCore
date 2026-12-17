//
//  VideoCacheDownloadControllerTests.swift
//  MossClientNetTests
//

import Foundation
import MossClientNet
import XCTest

final class VideoCacheDownloadControllerTests: XCTestCase {
    func testAsyncCacheCompletesOnMainThreadWithFinalProgress() {
        let controller = VideoCacheDownloadController()
        let completed = expectation(description: "Caching completed")
        let cacheURL = URL(fileURLWithPath: "/tmp/media-cache-test.mp4")
        var finalProgressReceived = false

        controller.startAsyncCache { _ in
            cacheURL
        } progress: { loadedLength, totalLength in
            XCTAssertTrue(Thread.isMainThread)
            XCTAssertEqual(loadedLength, 1)
            XCTAssertEqual(totalLength, 1)
            finalProgressReceived = true
        } completion: { url, error in
            XCTAssertTrue(Thread.isMainThread)
            XCTAssertTrue(finalProgressReceived)
            XCTAssertEqual(url, cacheURL)
            XCTAssertNil(error)
            completed.fulfill()
        }

        wait(for: [completed], timeout: 1)
    }

    func testCancelSuppressesCompletionAndPendingProgress() {
        let controller = VideoCacheDownloadController()
        let started = expectation(description: "Caching task started")
        let callback = expectation(description: "No callbacks after cancellation")
        callback.isInverted = true
        let cacheURL = URL(fileURLWithPath: "/tmp/media-cache-cancel-test.mp4")
        var continuation: CheckedContinuation<URL, Error>?

        controller.startAsyncCache { progress in
            try await withCheckedThrowingContinuation { pendingContinuation in
                continuation = pendingContinuation
                progress(0.5, 50, 100)
                started.fulfill()
            }
        } progress: { _, _ in
            callback.fulfill()
        } completion: { _, _ in
            callback.fulfill()
        }

        wait(for: [started], timeout: 1)
        controller.cancel()
        continuation?.resume(returning: cacheURL)

        // Covers the existing 0.5-second progress throttling window.
        wait(for: [callback], timeout: 0.7)
    }
}
