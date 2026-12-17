//
//  RemoteResourceURLBuilderTests.swift
//  MossClientNetTests
//

import Foundation
import MossClientNet
import XCTest

final class RemoteResourceURLBuilderTests: XCTestCase {
    private var environmentDelegate: ResourceRequestTestDelegate!

    override func setUp() {
        super.setUp()
        environmentDelegate = ResourceRequestTestDelegate()
        environmentDelegate.domain = "resources.example"
        NetworkEnvironment.setDelegate(environmentDelegate)
    }

    override func tearDown() {
        environmentDelegate = nil
        super.tearDown()
    }

    func testRelativeResourceUsesCurrentConfiguredResourceDomain() {
        let path = "/media/file.bin?download=1#preview"

        XCTAssertEqual(
            RemoteResourceURLBuilder.httpURLString(path),
            "https://resources.example/media/file.bin?download=1#preview"
        )

        environmentDelegate.domain = "updated.example/assets"

        XCTAssertEqual(
            RemoteResourceURLBuilder.httpURL(URL(string: path))?.absoluteString,
            "https://updated.example/assets/media/file.bin?download=1#preview"
        )
    }

    func testAbsoluteAndNonRootedURLsDoNotRequireResourceConfiguration() {
        environmentDelegate = nil
        let absoluteURL = URL(string: "https://another.example/file.bin?token=a+b=")!

        XCTAssertEqual(RemoteResourceURLBuilder.httpURL(absoluteURL), absoluteURL)
        XCTAssertEqual(RemoteResourceURLBuilder.httpURLString("media/file.bin"), "media/file.bin")
        XCTAssertNil(RemoteResourceURLBuilder.httpURL(nil))
    }

    func testPathDetectionRetainsExistingPrefixRule() {
        environmentDelegate = nil

        XCTAssertTrue(RemoteResourceURLBuilder.isRootRelativePath("/media/file.bin"))
        XCTAssertTrue(RemoteResourceURLBuilder.isRootRelativePath(URL(string: "/media/file.bin")))
        XCTAssertFalse(RemoteResourceURLBuilder.isRootRelativePath("media/file.bin"))
        XCTAssertFalse(RemoteResourceURLBuilder.isRootRelativePath("https://another.example/file.bin"))
        XCTAssertFalse(RemoteResourceURLBuilder.isRootRelativePath(nil))
    }

    func testResourceConcatenationPreservesSlashesAndQuery() {
        environmentDelegate.domain = "resources.example/"

        XCTAssertEqual(
            RemoteResourceURLBuilder.httpURLString("/media/file.bin?token=a+b%2Fc="),
            "https://resources.example//media/file.bin?token=a+b%2Fc="
        )
    }
}
