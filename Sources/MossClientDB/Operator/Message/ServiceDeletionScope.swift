//
//  ServiceDeletionScope.swift
//  MossClientDB
//

import Foundation

/// The chats a deletion from the service pubkey may touch, derived from its p tags.
///
/// A kind 5 only reaches this device when a p tag is this account's pubkey, a group gen key
/// of a group it belongs to, or a channel it belongs to. Each p tag allows one scope:
/// - this account's pubkey: direct messages only;
/// - a group gen key: messages of that group only;
/// - any other value (a channel id, or the other party of a direct chat): that chat only.
public struct ServiceDeletionScope: Equatable {
    public private(set) var chatIds: Set<String> = []
    public private(set) var includesDirectMessages = false

    /// - Parameters:
    ///   - pubkeyTags: All p tag values of the deletion event.
    ///   - myPubkey: This account's pubkey.
    ///   - groupIdForGenPubkey: Returns the group id that a gen pubkey belongs to, if any.
    public init(
        pubkeyTags: [String],
        myPubkey: String,
        groupIdForGenPubkey: (String) -> String?
    ) {
        for value in pubkeyTags where !value.isEmpty {
            if value == myPubkey {
                includesDirectMessages = true
            } else if let groupId = groupIdForGenPubkey(value) {
                chatIds.insert(groupId)
            } else {
                chatIds.insert(value)
            }
        }
    }

    public func contains(chatId: String, chatType: ChatType) -> Bool {
        if chatIds.contains(chatId) {
            return true
        }
        return includesDirectMessages && chatType == .dm
    }
}
