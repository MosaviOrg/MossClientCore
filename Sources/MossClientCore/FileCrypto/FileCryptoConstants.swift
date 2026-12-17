//
//  FileCryptoConstants.swift
//  MossClientCore
//

import Foundation

/// Constants shared by the encrypted file format and encryption operations.
public enum FileCryptoConstants {
    /// The size of a SHA-256 file hash in bytes.
    public static let fileHashSize = 32
    /// The size of an AES-256 file key in bytes.
    public static let fileKeySize = 32
    /// The size of the caller-provided derivation salt in bytes.
    public static let derivationSaltSize = 32
    /// The size of an AES-GCM base nonce in bytes.
    public static let baseNonceSize = 12
    /// The size of an AES-GCM authentication tag in bytes.
    public static let gcmTagSize = 16
    /// The default plaintext chunk size (5 MB).
    public static let defaultChunkSize: UInt64 = 5_242_880
    /// The plaintext chunk size used for video and audio files (1 MB).
    public static let mediaChunkSize: UInt64 = 1_048_576
}
