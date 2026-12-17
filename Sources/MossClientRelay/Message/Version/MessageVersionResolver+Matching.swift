//
//  MessageVersionResolver+Matching.swift
//  MOSS
//

import Foundation
import MossNostrKit

extension MessageVersionResolver {
    // MARK: - Rule Matching

    /// Checks whether a single rule matches.
    /// - Parameters:
    ///   - rule: The rule.
    ///   - tags: The message's tags array.
    ///   - content: The message content.
    /// - Returns: Whether the rule matches.
    /// - Note: Different condition types are combined with AND; the relationship among multiple values of the same type is determined by the matchMode field.
    func matchRule(_ rule: MessageVersionRule, tags: [Tag], content: String) -> Bool {
        switch rule.matchMode {
        case .or:
            return matchRuleWithOr(rule, tags: tags, content: content)
        case .and:
            return matchRuleWithAnd(rule, tags: tags, content: content)
        }
    }

    /// Checks the rule using OR logic (any element in the array matching is sufficient).
    private func matchRuleWithOr(_ rule: MessageVersionRule, tags: [Tag], content: String) -> Bool {
        let conditions = rule.conditions
        var hasAnyCondition = false

        // Check the msg_type condition.
        if let requiredTypes = conditions.msgType, !requiredTypes.isEmpty {
            hasAnyCondition = true
            guard let msgType = getMsgType(from: tags), requiredTypes.contains(msgType) else {
                return false
            }
        }

        // Check the tags condition.
        if let requiredTags = conditions.tags, !requiredTags.isEmpty {
            hasAnyCondition = true
            if !requiredTags.contains(where: { hasTag(name: $0, in: tags) }) {
                return false
            }
        }

        // Check the extra_fields condition.
        if let requiredFields = conditions.extraFields, !requiredFields.isEmpty {
            hasAnyCondition = true
            let extraJson = getExtraJson(from: tags)
            if !requiredFields.contains(where: { extraJson?[$0] != nil }) {
                return false
            }
        }

        // Check the content condition.
        if let requiredContents = conditions.content, !requiredContents.isEmpty {
            hasAnyCondition = true
            if !requiredContents.contains(where: { content.contains($0) }) {
                return false
            }
        }

        return hasAnyCondition
    }

    /// Checks the rule using AND logic (all elements in the array must match).
    private func matchRuleWithAnd(_ rule: MessageVersionRule, tags: [Tag], content: String) -> Bool {
        let conditions = rule.conditions
        var hasAnyCondition = false

        // Check the msg_type condition.
        if let requiredTypes = conditions.msgType, !requiredTypes.isEmpty {
            hasAnyCondition = true
            guard let msgType = getMsgType(from: tags), requiredTypes.allSatisfy({ $0 == msgType }) else {
                return false
            }
        }

        // Check the tags condition.
        if let requiredTags = conditions.tags, !requiredTags.isEmpty {
            hasAnyCondition = true
            if !requiredTags.allSatisfy({ hasTag(name: $0, in: tags) }) {
                return false
            }
        }

        // Check the extra_fields condition.
        if let requiredFields = conditions.extraFields, !requiredFields.isEmpty {
            hasAnyCondition = true
            let extraJson = getExtraJson(from: tags)
            if !requiredFields.allSatisfy({ extraJson?[$0] != nil }) {
                return false
            }
        }

        // Check the content condition.
        if let requiredContents = conditions.content, !requiredContents.isEmpty {
            hasAnyCondition = true
            if !requiredContents.allSatisfy({ content.contains($0) }) {
                return false
            }
        }

        return hasAnyCondition
    }

    /// Checks whether a tag with the specified name exists in tags.
    /// - Parameters:
    ///   - name: The tag name.
    ///   - tags: The tags array.
    /// - Returns: Whether the tag exists.
    private func hasTag(name: String, in tags: [Tag]) -> Bool {
        return tags.contains { $0.name == name }
    }

    /// Returns the value of the msg_type tag.
    /// - Parameter tags: The tags array.
    /// - Returns: The msg_type value, or nil if it does not exist.
    private func getMsgType(from tags: [Tag]) -> String? {
        guard let tag = tags.first(where: { $0.name == TagName.messageType.rawValue }) else {
            return nil
        }
        return tag.value
    }

    /// Returns the JSON dictionary of the extra tag.
    /// - Parameter tags: The tags array.
    /// - Returns: The parsed JSON dictionary, or nil if it does not exist or parsing fails.
    private func getExtraJson(from tags: [Tag]) -> [String: Any]? {
        guard let extraTag = tags.first(where: { $0.name == TagName.extra.rawValue }) else {
            return nil
        }

        guard let data = extraTag.value.data(using: .utf8),
            let json = try? JSONSerialization.jsonObject(with: data, options: []) as? [String: Any]
        else {
            return nil
        }

        return json
    }
}
