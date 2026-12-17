//
//  MessageVersionResolver.swift
//  MOSS
//

import Foundation
import MossClientCore
import MossNostrKit

// MARK: - Message Version Resolver

/// Message version resolver.
/// Automatically computes the minimum supported version from a message's tags.
public final class MessageVersionResolver {

    // MARK: - Singleton

    public static let shared = MessageVersionResolver()

    // MARK: - Properties

    /// The parsed configuration.
    var config: MessageVersionConfig? = MessageVersionConfig(
        version: "fallback-empty",
        rules: []
    )

    // MARK: - Initialization

    private init() {}

    // MARK: - Public Methods

    /// Returns the version number and localized string for the given tags and content.
    /// - Parameters:
    ///   - tags: The message's tags array.
    ///   - content: The message content.
    /// - Returns: A result containing the version number and localization key, or nil if no rule matches.
    public func resolve(tags: [Tag], content: String = "") -> MessageVersionResolveResult? {
        guard let config else {
            MSLogger.error("MessageVersionResolver config is nil", category: .relay)
            return nil
        }

        // Iterate over the rules (already sorted by version in descending order) and return the first matching version.
        if let matchedRule = config.rules.first(where: { matchRule($0, tags: tags, content: content) }) {
            return MessageVersionResolveResult(version: matchedRule.version, localization: matchedRule.localization)
        }

        // Return nil if nothing matches.
        return nil
    }

    /// Reloads the configuration.
    public func reloadConfig(at url: URL, decryptKey: String) throws {
        try loadConfig(at: url, decryptKey: decryptKey)
    }
}
