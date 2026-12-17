//
//  AccountDatabaseCipher.swift
//  MossClientDB
//

import CryptoKit
import Foundation
import MossKit
import WCDBSwift

/// Encryption configuration for the account database.
public enum AccountDatabaseCipher {
    /// Domain separation label for deriving the database key. Changing it makes
    /// existing encrypted databases unreadable.
    static let keyDerivationLabel = "moss-db-v1"

    /// Length of the derived database key, in bytes.
    static let derivedKeyByteCount = 32

    /// Errors raised while opening an encrypted account database.
    public enum CipherError: LocalizedError, Equatable {
        /// The private key is empty or is not valid hex.
        case invalidPrivateKey
        /// The linked SQLite library is not SQLCipher, so encryption is unavailable.
        case cipherUnavailable
        /// The derived key cannot open the database (wrong key, damaged file,
        /// or a database created by an earlier version).
        case cannotOpen
        /// The database file is still plaintext after opening.
        case databaseNotEncrypted

        public var errorDescription: String? {
            switch self {
            case .invalidPrivateKey:
                return "Account private key is empty or not valid hex"
            case .cipherUnavailable:
                return "SQLCipher is unavailable"
            case .cannotOpen:
                return "Account database cannot be opened with the derived cipher key"
            case .databaseNotEncrypted:
                return "Account database file is not encrypted"
            }
        }
    }

    /// Sets the encryption key for the database.
    ///
    /// Passing `nil` means the database is accessed as plaintext.
    public static func apply(_ key: Data?, to database: Database) {
        database.setCipher(key: key)
    }

    /// Derives the database key from the account private key.
    ///
    /// Uses HKDF-SHA256 with ``keyDerivationLabel`` as the salt and an `info`
    /// value bound to the account public key, producing 32 bytes. The private
    /// key itself is never handed to SQLCipher.
    ///
    /// - Parameters:
    ///   - privateKey: The account private key as a hex string (either case).
    ///   - pubkey: The account public key, binding the derived key to this account.
    /// - Returns: A 32-byte database key.
    /// - Throws: ``CipherError/invalidPrivateKey`` if the private key is empty or not valid hex.
    public static func deriveKey(privateKey: String, pubkey: String) throws -> Data {
        guard let keyMaterial = Data(accountKeyHex: privateKey), !keyMaterial.isEmpty else {
            throw CipherError.invalidPrivateKey
        }
        let derived = HKDF<SHA256>.deriveKey(
            inputKeyMaterial: SymmetricKey(data: keyMaterial),
            salt: Data(keyDerivationLabel.utf8),
            info: Data("\(keyDerivationLabel)|\(pubkey.lowercased())".utf8),
            outputByteCount: derivedKeyByteCount
        )
        return derived.withUnsafeBytes { Data($0) }
    }

    /// Returns whether the linked SQLite library is SQLCipher.
    ///
    /// Without SQLCipher, `setCipher` has no effect and the database would be
    /// created as plaintext, so this must be checked before use.
    ///
    /// - Throws: The underlying error if the handle cannot be opened. WCDB reads
    ///   the first page while opening a handle, so a wrong key also fails here;
    ///   callers must not treat that as "SQLCipher is unavailable".
    static func isCipherAvailable(on database: Database) throws -> Bool {
        let statement = StatementPragma().pragma(.cipherVersion)
        guard let value = try database.getValue(from: statement) else {
            return false
        }
        return !value.stringValue.isEmpty
    }

    /// Returns whether the file starts with the plaintext SQLite header
    /// (`SQLite format 3\0`).
    ///
    /// Returns `false` for a missing or empty file.
    static func hasPlaintextHeader(atPath path: String) -> Bool {
        guard let handle = FileHandle(forReadingAtPath: path) else {
            return false
        }
        defer { try? handle.close() }
        let header = handle.readData(ofLength: plaintextHeader.count)
        return header == plaintextHeader
    }

    private static let plaintextHeader = Data("SQLite format 3\u{0}".utf8)
}

private extension Data {
    /// Decodes a hex string. Returns `nil` for odd lengths or non-hex characters.
    init?(accountKeyHex hexString: String) {
        let characters = Array(hexString.utf8)
        guard characters.count.isMultiple(of: 2) else { return nil }
        var bytes = [UInt8]()
        bytes.reserveCapacity(characters.count / 2)
        var index = 0
        while index < characters.count {
            guard let high = Self.nibble(characters[index]),
                  let low = Self.nibble(characters[index + 1]) else {
                return nil
            }
            bytes.append(high << 4 | low)
            index += 2
        }
        self.init(bytes)
    }

    static func nibble(_ character: UInt8) -> UInt8? {
        switch character {
        case UInt8(ascii: "0")...UInt8(ascii: "9"):
            return character - UInt8(ascii: "0")
        case UInt8(ascii: "a")...UInt8(ascii: "f"):
            return character - UInt8(ascii: "a") + 10
        case UInt8(ascii: "A")...UInt8(ascii: "F"):
            return character - UInt8(ascii: "A") + 10
        default:
            return nil
        }
    }
}
