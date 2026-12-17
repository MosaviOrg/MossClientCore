//
//  FileCryptoError.swift
//  MossClientCore
//

import Foundation

/// Errors that occur during file encryption or decryption.
public enum FileCryptoError: LocalizedError, Equatable {
    case invalidFileHash(String)
    case saltUnavailable(String)
    case invalidChunkSize
    case fileNotFound(URL)
    case fileReadFailed(String)
    case encryptionFailed(String)
    case decryptionFailed(String)
    case invalidHeader
    case headerVersionMismatch(expected: UInt8, actual: UInt8)
    case invalidChunkRange
    case incompleteEncryptedChunkData
    case authenticationFailed  // GCM tag verification failed.
    /// The real ciphertext length does not match the header layout (truncated or extended).
    case encryptedSizeMismatch(expected: UInt64, actual: UInt64)
    /// The decrypted plaintext hash does not match the expected `file_hash`.
    case fileHashMismatch

    public var errorDescription: String? {
        switch self {
        case .invalidFileHash(let reason):
            return "Invalid file hash: \(reason)"
        case .saltUnavailable(let reason):
            return "Salt unavailable: \(reason)"
        case .invalidChunkSize:
            return "Invalid chunk size"
        case .fileNotFound(let url):
            return "File not found: \(url.path)"
        case .fileReadFailed(let reason):
            return "File read failed: \(reason)"
        case .encryptionFailed(let reason):
            return "Encryption failed: \(reason)"
        case .decryptionFailed(let reason):
            return "Decryption failed: \(reason)"
        case .invalidHeader:
            return "Invalid encrypted file header"
        case .headerVersionMismatch(let expected, let actual):
            return "Header version mismatch: expected \(expected), got \(actual)"
        case .invalidChunkRange:
            return "Invalid encrypted file chunk range"
        case .incompleteEncryptedChunkData:
            return "Incomplete encrypted file chunk data"
        case .authenticationFailed:
            return "GCM authentication failed - data may be corrupted or tampered"
        case .encryptedSizeMismatch(let expected, let actual):
            return "Encrypted size mismatch: expected \(expected), got \(actual)"
        case .fileHashMismatch:
            return "Decrypted file hash does not match the expected file hash"
        }
    }
}
