//
//  ParsedTextTests.swift
//  MossClientDB
//

import Foundation
import XCTest
@testable import MossClientDB

/// Locks text parsing and persisted Codable behavior during the SDK migration.
final class ParsedTextTests: XCTestCase {
    func testParseEmptyEventContent() {
        XCTAssertTrue(parseEventContent("").isEmpty)
    }

    func testParseImageURLWithDimensions() throws {
        let content = "before https://example.com/image.jpg?width=120&height=80 after"
        let parsed = parseEventContent(content)

        XCTAssertEqual(parsed.count, 3)
        guard case .text(content: "before ") = parsed[0] else {
            return XCTFail("Expected leading text")
        }
        guard case let .image(imageContent, url, width, height) = parsed[1] else {
            return XCTFail("Expected image")
        }
        XCTAssertEqual(imageContent, "https://example.com/image.jpg?width=120&height=80")
        XCTAssertEqual(url.absoluteString, imageContent)
        XCTAssertEqual(width, 120)
        XCTAssertEqual(height, 80)
        guard case .text(content: " after") = parsed[2] else {
            return XCTFail("Expected trailing text")
        }
    }

    func testDecodeStoredTextValue() throws {
        let storedValue = Data(#"{"text":{"content":"hello"}}"#.utf8)
        let parsed = try JSONDecoder().decode(ParsedText.self, from: storedValue)

        guard case .text(content: "hello") = parsed else {
            return XCTFail("Expected the stored text payload to remain decodable")
        }
    }

    func testNormalizeNewlinesAroundImages() throws {
        let imageURL = try XCTUnwrap(URL(string: "https://example.com/image.jpg"))
        let image = ParsedText.image(
            content: imageURL.absoluteString,
            url: imageURL,
            width: nil,
            height: nil
        )

        let imageThenText = processImageTextPairs([image, .text(content: "\ncaption")])
        guard case .text(content: "caption") = imageThenText[1] else {
            return XCTFail("Expected the leading newline to be removed")
        }

        let textThenImage = processTextImagePairs(list: [.text(content: "caption\n"), image])
        guard case .text(content: "caption") = textThenImage[0] else {
            return XCTFail("Expected the trailing newline to be removed")
        }
    }
}
