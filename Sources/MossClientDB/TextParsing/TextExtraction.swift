//
//  TextExtraction.swift
//  MossClientDB
//

import Foundation
import MossKit
import MossNostrKit

// These rules must stay consistent with the original in-app parser so that persisted
// ParsedText values and rendered content do not change after migration.
private let nostrURIRegex = try! NSRegularExpression(pattern: "nostr:(\(BECH32_REGEX))")
private let httpURLRegex = try! NSRegularExpression(
    pattern: HTTP_URL_REGEX_STRING,
    options: [.caseInsensitive]
)
private let imageExtensions = ["jpg", "jpeg", "png", "gif", "webp"]

/// Describes a regex rule and how to convert a matched substring into ParsedText.
private struct CustomParseShape {
    var pattern: NSRegularExpression
    var nonExhaustiveModeMaxMatchCount: Int?
    var renderText: ((String, [String]) -> ParsedText)?
}

/// Applies all configured rules and keeps unmatched substrings as plain text.
private struct TextExtraction {
    let text: String
    let patterns: [CustomParseShape]

    func parse() -> [ParsedText] {
        let nsText = text as NSString
        let fullRange = NSRange(location: 0, length: nsText.length)

        // Collect matches first so results from different rules are emitted in original content order.
        var allMatches: [(match: NSTextCheckingResult, pattern: CustomParseShape, range: NSRange)] = []

        for pattern in patterns {
            let matches = pattern.pattern.matches(in: text, options: [], range: fullRange)
            let maxMatches = pattern.nonExhaustiveModeMaxMatchCount ?? Int.max

            for match in matches.prefix(maxMatches) {
                allMatches.append((match, pattern, match.range))
            }
        }

        allMatches.sort { $0.range.location < $1.range.location }

        var results: [ParsedText] = []
        var currentIndex = 0

        for (match, pattern, range) in allMatches {
            // Keep each unmatched gap so text around matches is not lost.
            if range.location > currentIndex {
                let textBefore = nsText.substring(
                    with: NSRange(location: currentIndex, length: range.location - currentIndex)
                )
                results.append(.text(content: textBefore))
            }

            let matchedText = nsText.substring(with: range)
            var subMatches: [String] = []

            for groupIndex in 1..<match.numberOfRanges {
                let groupRange = match.range(at: groupIndex)
                if groupRange.location != NSNotFound {
                    subMatches.append(nsText.substring(with: groupRange))
                }
            }

            if let renderText = pattern.renderText {
                results.append(renderText(matchedText, subMatches))
            } else {
                results.append(.text(content: matchedText))
            }

            currentIndex = range.location + range.length
        }

        if currentIndex < nsText.length {
            results.append(.text(content: nsText.substring(from: currentIndex)))
        }

        return results
    }
}

/// Converts a supported NIP-19 identifier into the corresponding strongly typed pointer.
private let nostrMatcher = CustomParseShape(
    pattern: nostrURIRegex,
    renderText: { text, matches in
        guard let bech32 = matches.first,
              let (_, data) = try? Nip19.decode(bech32) else {
            return .text(content: text)
        }

        switch data {
        case .nprofile(let profilePointer):
            return .nprofile(content: text, data: profilePointer)
        case .nevent(let eventPointer):
            return .nevent(content: text, data: eventPointer)
        case .naddr(let addressPointer):
            return .naddr(content: text, data: addressPointer)
        case .nrelay(let relays):
            return .nrelay(content: text, data: relays)
        case .npub(let pubkey):
            return .npub(content: text, data: pubkey)
        }
    }
)

/// Distinguishes image URLs from regular links and keeps the original substring.
private let httpURLMatcher = CustomParseShape(
    pattern: httpURLRegex,
    renderText: { text, _ in
        guard let url = URL(string: text) else {
            return .text(content: text)
        }

        if isImageURL(url) {
            let dimensions = extractImageDimensions(from: url)
            return .image(
                content: text,
                url: url,
                width: dimensions.width,
                height: dimensions.height
            )
        }

        return .link(content: text, url: url)
    }
)

private let parsePatterns = [nostrMatcher, httpURLMatcher]

/// Splits event content into persistable text, Nostr identifier, link, and image fragments.
///
/// - Parameter text: The original message or post content.
/// - Returns: Ordered parsed fragments; an empty array if the content is empty.
public func parseEventContent(_ text: String) -> [ParsedText] {
    guard !text.isEmpty else {
        return []
    }

    return TextExtraction(text: text, patterns: parsePatterns).parse()
}

private func isImageURL(_ url: URL) -> Bool {
    imageExtensions.contains(url.pathExtension.lowercased())
}

/// Reads an optional image size from existing `width` and `height` query parameters.
private func extractImageDimensions(from url: URL) -> (width: CGFloat?, height: CGFloat?) {
    var width: CGFloat?
    var height: CGFloat?
    let components = URLComponents(url: url, resolvingAgainstBaseURL: false)

    guard let queryItems = components?.queryItems else {
        return (nil, nil)
    }

    for item in queryItems {
        if item.name == "width",
           let value = item.value,
           let intValue = Int(value) {
            width = CGFloat(intValue)
        }
        if item.name == "height",
           let value = item.value,
           let intValue = Int(value) {
            height = CGFloat(intValue)
        }
    }

    return (width, height)
}
