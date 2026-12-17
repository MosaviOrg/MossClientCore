//
//  MessageVersionResolver+Models.swift
//  MOSS
//

import Foundation

// MARK: - Data Models

/// Message version rule configuration.
struct MessageVersionConfig: Codable {
    /// The configuration file version.
    let version: String?
    /// The rules array, sorted by version in descending order.
    let rules: [MessageVersionRule]
}

/// A single version rule.
struct MessageVersionRule: Codable {
    /// The version number returned when this rule matches.
    let version: String
    /// The localization key used to prompt the user to upgrade the client (optional).
    let localization: String?
    /// A rule description for maintainability.
    let description: String?
    /// The logical relationship among array elements.
    let matchMode: ConditionMatchMode
    /// The match conditions.
    let conditions: RuleConditions

    enum CodingKeys: String, CodingKey {
        case version
        case localization
        case description
        case matchMode = "match_mode"
        case conditions
    }
}

/// Rule match conditions.
struct RuleConditions: Codable {
    /// TagNames that must be present.
    let tags: [String]?
    /// extra fields that must be present.
    let extraFields: [String]?
    /// The list of msg_type values.
    let msgType: [String]?
    /// Strings the message content must contain.
    let content: [String]?

    enum CodingKeys: String, CodingKey {
        case tags
        case extraFields = "extra_fields"
        case msgType = "msg_type"
        case content
    }
}

/// The logical relationship within a condition array.
enum ConditionMatchMode: String, Codable {
    /// Any element in the array matching is sufficient.
    case or
    /// All elements in the array must match.
    case and
}

/// The message version resolution result.
public struct MessageVersionResolveResult {
    /// The version number.
    public let version: String
    /// The localization key used to prompt the user to upgrade the client (optional).
    public let localization: String?
}
