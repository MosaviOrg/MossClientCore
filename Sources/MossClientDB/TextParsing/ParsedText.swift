//
//  ParsedText.swift
//  MossClientDB
//

import Foundation
import MossNostrKit

/// A persisted fragment produced by parsing message or post content.
///
/// This `Codable` representation is already stored in existing databases; enum case names, associated value labels, and types
/// must remain backward compatible.
public enum ParsedText: Codable {
    /// A NIP-19 profile pointer and its original content substring.
    case nprofile(content: String, data: ProfilePointer)
    /// A NIP-19 relay list and its original content substring.
    case nrelay(content: String, data: [String])
    /// A NIP-19 event pointer and its original content substring.
    case nevent(content: String, data: EventPointer)
    /// A NIP-19 address pointer and its original content substring.
    case naddr(content: String, data: AddressPointer)
    /// A decoded public key and its original content substring.
    case npub(content: String, data: String)
    /// A decoded note identifier and its original content substring.
    case note(content: String, data: String)

    /// A non-image URL.
    case link(content: String, url: URL)
    /// An image URL, with an optional size extracted from query parameters.
    case image(content: String, url: URL, width: CGFloat?, height: CGFloat?)
    /// Plain text that does not match any other supported pattern.
    case text(content: String)
}
