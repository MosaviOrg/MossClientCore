//
//  MessageEvent+Decryption.swift
//  MossClientRelay
//

import MossClientDB
import MossClientCore
import MossKit
import MossNostrKit

enum EncryptExtraFieldOfMessageEvent: String, CaseIterable {
    case fileKey
    case fileName
    case cover
    case thumbnail

    func value(from tagExtra: EventTagExtra) -> String? {
        switch self {
        case .fileKey:
            return tagExtra.fileKey
        case .fileName:
            return tagExtra.fileName
        case .cover:
            return tagExtra.cover
        case .thumbnail:
            return tagExtra.thumbnail
        }
    }

    func assign(_ value: String?, to tagExtra: inout EventTagExtra) {
        switch self {
        case .fileKey:
            tagExtra.fileKey = value
        case .fileName:
            tagExtra.fileName = value
        case .cover:
            tagExtra.cover = value
        case .thumbnail:
            tagExtra.thumbnail = value
        }
    }
}

public extension MessageEventOfDM {
    func decryptedContent(using keypair: KeyPair) throws -> String {
        let msgType = MessageType(rawValue: type)
        switch msgType {
        case .call:
            // Direct voice calls
            return content
        default:
            // All other types require decryption by default,
            // so new kind4 types automatically support decryption.
            break
        }

        decryptedTagExtra(using: keypair)

        let myPubkey = keypair.publicKeyHex
        // Get the other party's pubkey.
        let counterpartPubkey = getDecryptingPubkey(myPubkey: myPubkey)

        guard let counterpartPubkey else {
            throw NIP04EncryptingError.pubkeyInvalid
        }

        return try decrypt(
            encryptedContent: content,
            privateKey: keypair.privateKeyHex,
            publicKey: counterpartPubkey
        )
    }

    // MARK: - Tag Extras

    /// Decrypts the fields in EventTagExtra.
    /// If present, replaces the object's original tags with tags containing the decrypted tagExtra.
    func decryptedTagExtra(using keypair: KeyPair) {
        let tagExtraStr = firstValueForTagName(.extra)
        guard var tagExtra = try? tagExtraStr?.parse(to: EventTagExtra.self) else {
            return
        }
        guard hasEncryptedTagExtra(in: tagExtra) else {
            return
        }

        for field in EncryptExtraFieldOfMessageEvent.allCases {
            let decryptedValue = decryptedExtraFor(field, in: tagExtra, using: keypair)
            field.assign(decryptedValue, to: &tagExtra)
        }

        if let tagExtraString = tagExtra.toJsonString() {
            // Remove the extra tag.
            var newTags = tags.filter { $0.name != TagName.extra.rawValue }
            // Add the decrypted extra tag.
            newTags.append(Tag.extra(tagExtraString))
            self.tags = newTags
        }
    }

    /// Decrypts the fields in EventTagExtra and returns the decrypted string.
    /// Returns the original string if decryption fails.
    private func decryptedExtraFor(
        _ field: EncryptExtraFieldOfMessageEvent,
        in tagExtra: EventTagExtra,
        using keypair: KeyPair
    ) -> String? {
        // Get the corresponding encrypted field.
        guard let encryptedString = field.value(from: tagExtra) else {
            return nil
        }

        let myPubkey = keypair.publicKeyHex
        // Get the other party's pubkey.
        let decryptingPubkey = getDecryptingPubkey(myPubkey: myPubkey)
        guard let decryptingPubkey else {
            MSLogger.error(
                "Failed to get decrypting pubkey for tag extra field: \(field.rawValue)",
                category: .relay
            )
            return encryptedString
        }

        do {
            return try decrypt(
                encryptedContent: encryptedString,
                privateKey: keypair.privateKeyHex,
                publicKey: decryptingPubkey
            )
        } catch {
            MSLogger.error(
                "Failed to decrypt tag extra field: \(field.rawValue), error: \(error)",
                category: .relay
            )
            return encryptedString
        }
    }

    /// Determines whether EventTagExtra contains fields that need decryption.
    private func hasEncryptedTagExtra(in tagExtra: EventTagExtra) -> Bool {
        for field in EncryptExtraFieldOfMessageEvent.allCases where field.value(from: tagExtra) != nil {
            return true
        }
        return false
    }

    // MARK: - Public Keys

    /// Returns the pubkey used for decryption.
    /// - Parameter myPubkey: The current user's pubkey.
    /// - Returns: The pubkey used for decryption.
    private func getDecryptingPubkey(myPubkey: String) -> String? {
        if pubkey == myPubkey {
            return firstValueForTagName(.pubkey)
        } else {
            return pubkey
        }
    }
}
