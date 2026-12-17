//
//  RecallAuthorization.swift
//  MossClientDB
//

import Foundation

/// Decides whether a kind 5 recall comes from the sender of the message.
///
/// - Direct messages and channels: the sender signs the kind 5, so the signer must be the message author.
/// - Groups: the kind 5 is signed with the one-time key of the message's gift wrap,
///   so the signer must be that gift wrap's pubkey.
/// - No signer: a recall made on this device, or a record written by an earlier version;
///   accepted as before.
///
/// Signature validity is checked when events are received; this only decides who may recall.
public enum RecallAuthorization {
    /// - Parameters:
    ///   - deleterPubkey: The signer of the kind 5.
    ///   - messageAuthor: The author of the recalled message.
    ///   - wrapperPubkeys: The gift wrap pubkeys of the message (group messages only).
    public static func isAuthorized(
        deleterPubkey: String?,
        messageAuthor: String,
        wrapperPubkeys: [String] = []
    ) -> Bool {
        guard let deleterPubkey, !deleterPubkey.isEmpty else {
            return true
        }
        if deleterPubkey == messageAuthor {
            return true
        }
        return wrapperPubkeys.contains(deleterPubkey)
    }
}
