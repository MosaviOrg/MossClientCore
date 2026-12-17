//
//  VideoToolTests.swift
//  MossClientNetTests
//

import Foundation
import AVFoundation
import MossClientNet
import XCTest

final class VideoToolTests: XCTestCase {
    func testMissingVideoCompletesSynchronouslyWithoutRequestingHeaders() {
        var didComplete = false
        let delegate = ResourceRequestTestDelegate()
        NetworkEnvironment.configure(delegate: delegate)

        VideoTool.fetchVideoCover(
            localPathURL: nil,
            videoURL: nil
        ) { image in
            XCTAssertNil(image)
            didComplete = true
        }

        XCTAssertTrue(didComplete)
        XCTAssertEqual(delegate.keyPairReadCount, 0)
    }

    func testMissingSignatureKeepsDirectPlaybackURL() {
        let delegate = ResourceRequestTestDelegate()
        NetworkEnvironment.configure(delegate: delegate)
        let url = URL(string: "https://example.com/video.mp4")!

        let item = VideoTool.signedPlayerItem(url: url)
        let asset = item.asset as? AVURLAsset

        XCTAssertEqual(asset?.url, url)
        XCTAssertEqual(delegate.keyPairReadCount, 1)
    }
}
