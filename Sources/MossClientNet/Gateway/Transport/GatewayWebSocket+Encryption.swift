//
//  GatewayWebSocket+Encryption.swift
//  MossClientNet
//

import Foundation
import MossKit
import MossNostrKit

/// Transport encryption mode used by the current underlying WebSocket task.
enum GatewayWebSocketEncryptionMode {
    case plaintext
    case encrypted(key: Data)
}

extension GatewayWebSocket: NIP44v2Encrypting {

    // MARK: - Encryption

    /// Consistent with API body encryption; uses the app configuration and debug switch.
    private var shouldEncryptMessage: Bool {
        NetworkEnvironment.apiEncryptEnabled
    }

    /// Reads the server encryption public key from the current cache.
    private var botPubkey: String? {
        BotPubkeyCache.shared.getPubkey()
    }

    /// Generates a separate AES key each time an underlying task is created, and uses NIP44v2 to generate the connection header.
    func makeEncryptionMode() throws -> (mode: GatewayWebSocketEncryptionMode, encryptedAESKey: String?) {
        guard shouldEncryptMessage else {
            return (.plaintext, nil)
        }
        guard let botPubkey else {
            throw GatewayWebSocketEncryptionError.missingBotPubkey
        }

        let aesKey = try SecureRandom.data(count: 32)
        let encryptedAESKey = try encryptWithBytes(
            plaintext: aesKey,
            privateKeyA: keyPair.privateKeyHex,
            publicKeyB: botPubkey
        )
        return (.encrypted(key: aesKey), encryptedAESKey)
    }

    /// Business messages in an encrypted session are all converted to raw binary ciphertext.
    func encryptedMessage(
        _ message: URLSessionWebSocketTask.Message,
        encryptionMode: GatewayWebSocketEncryptionMode
    ) throws -> URLSessionWebSocketTask.Message {
        guard case .encrypted(let key) = encryptionMode else {
            return message
        }

        let plaintext: Data
        switch message {
        case .data(let data):
            plaintext = data
        case .string(let string):
            guard let data = string.data(using: .utf8) else {
                throw GatewayWebSocketEncryptionError.invalidUTF8Message
            }
            plaintext = data
        @unknown default:
            throw GatewayWebSocketEncryptionError.unsupportedFrame
        }

        let ciphertext = try AESCBC.encrypt(
            plaintext,
            using: key,
            initializationVector: Data(
                key.prefix(AESCBC.initializationVectorSize)
            )
        )
        return .data(ciphertext)
    }

    /// An encrypted session only accepts binary frames; after decryption, messages enter the existing message routing.
    func decryptedMessage(
        _ message: URLSessionWebSocketTask.Message,
        encryptionMode: GatewayWebSocketEncryptionMode
    ) throws -> URLSessionWebSocketTask.Message {
        guard case .encrypted(let key) = encryptionMode else {
            return message
        }
        guard case .data(let ciphertext) = message else {
            throw GatewayWebSocketEncryptionError.unsupportedFrame
        }

        let plaintext = try AESCBC.decrypt(
            ciphertext,
            using: key,
            initializationVector: Data(
                key.prefix(AESCBC.initializationVectorSize)
            )
        )
        return .data(plaintext)
    }
}

private enum GatewayWebSocketEncryptionError: Error {
    case missingBotPubkey
    case invalidUTF8Message
    case unsupportedFrame
}
