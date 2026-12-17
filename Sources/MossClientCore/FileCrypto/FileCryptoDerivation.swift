//
//  FileCryptoDerivation.swift
//  MossClientCore
//

import CryptoKit
import Foundation
import MossKitExtension

/// Derives the file encryption identifier, key, and nonce.
/// Derivation uses HKDF-SHA256 (RFC 5869) with `file_hash` as the input key material,
/// and the domain constants, caller-provided salt, and `chunkSize` as derivation inputs.
public enum FileCryptoDerivation {
    /// The default chunk size (5 MB).
    public static let defaultChunkSize =
        FileCryptoConstants.defaultChunkSize
    /// The chunk size used for video and audio files (1 MB).
    public static let mediaChunkSize =
        FileCryptoConstants.mediaChunkSize

    // MARK: - Chunk Size Conversion

    /// Converts the chunk size to 8 bytes of big-endian data.
    ///
    /// Including this value in the derivation ensures that different chunk sizes produce different keys and file IDs,
    /// which prevents key reuse when variable chunk sizes are supported.
    public static func chunkSizeBE8(_ chunkSize: UInt64) -> Data {
        var bigEndian = chunkSize.bigEndian
        return withUnsafeBytes(of: &bigEndian) { Data($0) }
    }

    // MARK: - Input Validation

    /// Validates `fileHash` and converts it to 32 bytes of data.
    public static func validatedFileHashBytes(
        _ fileHash: String
    ) throws -> Data {
        guard let fileHashBytes = fileHash.hexDecoded,
              fileHashBytes.count == FileCryptoConstants.fileHashSize
        else {
            throw FileCryptoError.invalidFileHash(
                "fileHash must be a 64-character hex string"
            )
        }
        return fileHashBytes
    }

    /// Validates that the derivation salt contains exactly 32 bytes.
    public static func validatedSaltBytes(_ saltBytes: Data) throws -> Data {
        guard saltBytes.count == FileCryptoConstants.derivationSaltSize else {
            throw FileCryptoError.saltUnavailable(
                "saltBytes must be 32 bytes"
            )
        }
        return saltBytes
    }

    // MARK: - File ID Derivation

    /// Derives the file ID.
    /// - Parameters:
    ///   - fileHash: The SHA-256 digest as 64 lowercase hexadecimal characters.
    ///   - chunkSize: The chunk size in bytes.
    ///   - saltBytes: The 32-byte caller-provided derivation salt.
    /// - Returns: The file ID as 64 lowercase hexadecimal characters.
    ///
    /// Algorithm: `file_id = hex_lower(SHA-256("file-id:v1" || chunkSize_be8 || salt_bytes || file_hash_bytes))`
    public static func deriveFileId(
        fileHash: String,
        chunkSize: UInt64,
        saltBytes: Data
    ) throws -> String {
        let fileHashBytes = try validatedFileHashBytes(fileHash)
        let validatedSaltBytes = try validatedSaltBytes(saltBytes)
        let digest = SecureHash.sha256(
            Data("file-id:v1".utf8)
                + chunkSizeBE8(chunkSize)
                + validatedSaltBytes
                + fileHashBytes
        )
        return digest.hexString
    }

    // MARK: - Key and Nonce Derivation

    /// Derives the file key and base nonce.
    /// - Parameters:
    ///   - fileHash: The SHA-256 digest as 64 lowercase hexadecimal characters.
    ///   - chunkSize: The chunk size in bytes.
    ///   - saltBytes: The 32-byte caller-provided derivation salt.
    /// - Returns: The 32-byte file key and the 12-byte base nonce.
    ///
    /// HKDF-SHA256 derivation rules:
    /// - `file_key = HKDF(ikm: file_hash_bytes, salt: "file:salt:v1" || salt_bytes, info: "file-key:v1" || chunkSize_be8, len: 32)`
    /// - `base_nonce = HKDF(ikm: file_hash_bytes, salt: "file:salt:v1" || salt_bytes, info: "file-nonce:v1" || chunkSize_be8, len: 12)`
    public static func deriveFileKeyAndBaseNonce(
        fileHash: String,
        chunkSize: UInt64,
        saltBytes: Data
    ) throws -> (fileKey: Data, baseNonce: Data) {
        let fileHashBytes = try validatedFileHashBytes(fileHash)
        let validatedSaltBytes = try validatedSaltBytes(saltBytes)
        let salt = Data("file:salt:v1".utf8) + validatedSaltBytes
        let chunkSizeBytes = chunkSizeBE8(chunkSize)

        let fileKey = try SecureKeyDerivation.hkdfSHA256(
            inputKeyMaterial: fileHashBytes,
            salt: salt,
            info: Data("file-key:v1".utf8) + chunkSizeBytes,
            outputByteCount: FileCryptoConstants.fileKeySize
        )
        let baseNonce = try SecureKeyDerivation.hkdfSHA256(
            inputKeyMaterial: fileHashBytes,
            salt: salt,
            info: Data("file-nonce:v1".utf8) + chunkSizeBytes,
            outputByteCount: FileCryptoConstants.baseNonceSize
        )
        return (fileKey, baseNonce)
    }

    /// Derives the nonce for a single chunk.
    /// - Parameters:
    ///   - baseNonce: The 12-byte base nonce.
    ///   - chunkIndex: The zero-based chunk index.
    /// - Returns: `AES.GCM.Nonce`.
    ///
    /// Rule: `nonce = base_nonce XOR (chunkIndex as 4-byte BE, padded to 12 bytes)`.
    public static func deriveChunkNonce(
        baseNonce: Data,
        chunkIndex: UInt32
    ) throws -> AES.GCM.Nonce {
        guard baseNonce.count == FileCryptoConstants.baseNonceSize else {
            throw FileCryptoError.encryptionFailed(
                "baseNonce must be 12 bytes"
            )
        }

        var nonceBytes = [UInt8](baseNonce)
        var indexBigEndian = chunkIndex.bigEndian
        let indexBytes = withUnsafeBytes(of: &indexBigEndian) { Array($0) }

        // XOR the index into the last 4 bytes (offsets 8-11).
        for index in 0..<4 {
            nonceBytes[8 + index] ^= indexBytes[index]
        }
        return try AES.GCM.Nonce(data: Data(nonceBytes))
    }
}
