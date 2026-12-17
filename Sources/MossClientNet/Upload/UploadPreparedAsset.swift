//
//  UploadPreparedAsset.swift
//  MossClientNet
//

import Foundation
import MossClientCore
import MossKit
import UniformTypeIdentifiers

// MARK: - Prepared Asset

/// Upload preparation result for a single upload of one physical file.
/// This object caches the source file metadata, encryption derivation parameters, and the derived metadata required by the upload API,
/// for shared use by `FileUploadService`, `MediaBundleUploader`, and `EncryptedMultipartUploader`.
struct UploadPreparedAsset {
    let sourceURL: URL
    let originalFileHash: String
    let originalFileSize: UInt64
    let fileId: String
    let fileKey: Data
    let baseNonce: Data
    /// Chunk size used in the encryption stage.
    /// The main video uses a smaller `chunkSizeForVideo` so that Range decryption can later be done at a finer granularity.
    let cryptoChunkSize: UInt64
    /// Part size actually uploaded to the server.
    /// Multiple encrypted chunks are aggregated first and submitted as one upload part once they reach this threshold.
    let uploadPartSize: UInt64
    let totalChunks: Int
    let encryptedFileSize: UInt64
    let displayFileName: String
    let contentType: String

    var uploadFileName: String {
        displayFileName
    }

    var encryptionPrepareResult: FileEncryptionPrepareResult {
        FileEncryptionPrepareResult(
            originalFileHash: originalFileHash,
            fileId: fileId,
            fileKey: fileKey,
            baseNonce: baseNonce,
            originalSize: originalFileSize,
            totalChunks: totalChunks,
            chunkSize: cryptoChunkSize
        )
    }

    static func prepare(
        fileURL: URL,
        configuration: FileUploadEnvironment.Configuration,
        cryptoChunkSize: UInt64? = nil,
        uploadIdentifier: String? = nil,
        fileKeyOverride: Data? = nil,
        displayFileName: String? = nil
    ) throws -> UploadPreparedAsset {
        let resolvedCryptoChunkSize = cryptoChunkSize ?? configuration.uploadPartSize
        let encryptor = FileChunkEncryptor(chunkSize: resolvedCryptoChunkSize)
        let prepared = try encryptor.prepareEncryption(
            fileURL: fileURL,
            saltBytes: try encryptedFileSaltBytes(),
            fileKeyOverride: fileKeyOverride
        )
        return UploadPreparedAsset(
            sourceURL: fileURL,
            originalFileHash: prepared.originalFileHash,
            originalFileSize: prepared.originalSize,
            fileId: uploadIdentifier ?? prepared.fileId,
            fileKey: prepared.fileKey,
            baseNonce: prepared.baseNonce,
            cryptoChunkSize: prepared.chunkSize,
            uploadPartSize: configuration.uploadPartSize,
            totalChunks: prepared.totalChunks,
            encryptedFileSize: prepared.encryptedFileSize,
            displayFileName: displayFileName ?? fileURL.lastPathComponent,
            contentType: "application/octet-stream"
        )
    }

    /// Reads the latest salt when actually preparing the file, to avoid caching a snapshot taken at launch.
    private static func encryptedFileSaltBytes() throws -> Data {
        guard let salt = NetworkEnvironment.requiredDelegate.encryptedFileSalt,
              !salt.isEmpty
        else {
            throw FileCryptoError.saltUnavailable(
                "encryptedFileSalt is not provided by the host"
            )
        }
        guard let saltBytes = salt.hexDecoded else {
            throw FileCryptoError.saltUnavailable(
                "saltBytes must decode to 32 bytes"
            )
        }
        return try FileCryptoDerivation.validatedSaltBytes(saltBytes)
    }
}

// MARK: - Plain Prepared Asset

/// Preparation result for a single plaintext upload file.
/// Plaintext uploads only use the original file hash as the server file_id, without generating an encryption Header, file_key, or nonce.
struct PlainUploadPreparedAsset {
    let sourceURL: URL
    let fileId: String
    let originalFileHash: String
    let fileSize: UInt64
    let uploadPartSize: UInt64
    let displayFileName: String
    let contentType: String

    var totalParts: Int {
        return max(Int(ceil(Double(fileSize) / Double(uploadPartSize))), 1)
    }

    static func prepare(
        fileURL: URL,
        configuration: FileUploadEnvironment.Configuration,
        uploadIdentifier: String? = nil,
        displayFileName: String? = nil
    ) throws -> PlainUploadPreparedAsset {
        guard FileManager.default.fileExists(atPath: fileURL.path) else {
            throw FileUploadError.fileNotFound
        }

        guard let fileHash = try fileURL.hashOfFile() else {
            throw FileUploadError.fileHashFailed
        }

        let attributes = try FileManager.default.attributesOfItem(atPath: fileURL.path)
        guard let fileSize = attributes[.size] as? UInt64 else {
            throw FileUploadError.fileSizeUnavailable
        }

        return PlainUploadPreparedAsset(
            sourceURL: fileURL,
            fileId: uploadIdentifier ?? fileHash,
            originalFileHash: fileHash,
            fileSize: fileSize,
            uploadPartSize: configuration.uploadPartSize,
            displayFileName: displayFileName ?? fileURL.lastPathComponent,
            contentType: mimeType(for: fileURL)
        )
    }

    private static func mimeType(for fileURL: URL) -> String {
        let pathExtension = fileURL.pathExtension.lowercased()
        guard let type = UTType(filenameExtension: pathExtension),
            let mimeType = type.preferredMIMEType
        else {
            return "application/octet-stream"
        }
        return mimeType
    }
}
