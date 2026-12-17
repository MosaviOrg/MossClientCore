//
//  EventTagExtra+Encryption.swift
//  MossClientRelay
//

import MossClientDB
import MossNostrKit

private struct MessageTagExtraEncryptor: NIP04Encrypting {}

public extension EventTagExtra {
    /// Encrypts the encryptable fields of a direct message for the recipient.
    func encrypted(using keypair: KeyPair, recipientPubkey: String) throws -> EventTagExtra {
        var result = self
        let encryptor = MessageTagExtraEncryptor()

        for field in EncryptExtraFieldOfMessageEvent.allCases {
            guard let value = field.value(from: result) else {
                continue
            }
            let encryptedValue = try encryptor.encrypt(
                content: value,
                privateKey: keypair.privateKeyHex,
                publicKey: recipientPubkey
            )
            field.assign(encryptedValue, to: &result)
        }

        return result
    }
}
