//
//  MultipartUploadModels.swift
//  MossClientNet
//

import Foundation
import MossKit

/// File descriptor required by the multipart upload API.
/// Plaintext and encrypted uploads each build this descriptor according to their own rules.
struct MultipartUploadFileDescriptor {
    let fileId: String
    let fileName: String
    let fileSize: UInt64
    let contentType: String
    let partSize: UInt64
    let sourceURL: URL
    let totalParts: Int

    /// URL-encodes the file name, falling back to a UUID on failure, to prevent reserved characters from breaking the parsing of the gateway signature string.
    var gatewayEncodedFileName: String {
        return fileName.urlEncoded ?? UUID().uuidString
    }
}

/// Descriptor of a single S3 part upload task.
struct MultipartUploadPartRequest {
    let partNumber: Int
    let uploadData: Data
    let urlInfo: PresignedURLInfo
    let totalParts: Int
    let failureMessagePrefix: String
}

enum MultipartUploadError: LocalizedError {
    case fileNotFound
    case fileHashFailed
    case fileSizeUnavailable
    case uploadFailed(String)
    case uploadPlanMissing(partNumber: Int)
    case uploadPlanMismatch(expected: Int, actual: Int)
    case cancelled

    var errorDescription: String? {
        switch self {
        case .fileNotFound:
            return "File not found"
        case .fileHashFailed:
            return "Failed to calculate file hash"
        case .fileSizeUnavailable:
            return "Unable to get file size"
        case .uploadFailed(let message):
            return "Upload failed: \(message)"
        case .uploadPlanMissing(let partNumber):
            return "Missing upload plan for part \(partNumber)"
        case .uploadPlanMismatch(let expected, let actual):
            return "Upload plan mismatch, expected \(expected) parts, got \(actual)"
        case .cancelled:
            return "Upload cancelled"
        }
    }
}

/// Encrypted multipart upload result for a single physical file.
struct EncryptedMultipartUploadResult {
    /// Download path returned by the server for the business layer (absolute path)
    let downloadPath: String
    /// The fileId actually used for upload
    let fileId: String
    /// In the current implementation this holds the hash of the original file content, which differs from `fileId`.
    let originalFileHash: String
    /// 32-byte encryption key (used for message delivery)
    let fileKey: Data
    /// Number of upload parts for the current physical file.
    /// This value is already the final number of upload parts after aggregating multiple encrypted chunks.
    let totalParts: Int
}

/// Plaintext S3 multipart upload result for a single physical file.
struct PlainMultipartUploadResult {
    /// Remote path returned by the server.
    let downloadPath: String
    /// Plaintext uploads use the original file's SHA-256 as the server file_id.
    let fileId: String
    let originalFileHash: String
    let totalParts: Int
}
