//
//  FileUploadModels.swift
//  MossClientNet
//

import Foundation

// MARK: - Upload Status

public enum FileUploadStatus: Equatable {
    case pending
    case uploading
    case completed
    case failed
    case cancelled
}

// MARK: - Upload Strategy

enum FileUploadStrategy {
    case normal
    case chunked
}

// MARK: - Upload Encryption

/// How the content of a single logical upload task is processed.
public enum FileUploadEncryption {
    case encrypted
    case plain

    /// Stable identifier used when generating the task deduplication key.
    var taskKey: String {
        switch self {
        case .encrypted:
            return "encrypted"
        case .plain:
            return "plain"
        }
    }
}

// MARK: - Upload Execution Kind

/// Execution kind of a single logical upload task.
/// This kind determines whether the task uploads only the main resource or also needs to upload an image thumbnail / video cover.
public enum FileUploadExecutionKind {
    case imageBundle
    case videoBundle
    case singleAsset

    /// Stable identifier used when generating the task deduplication key.
    /// If the same source file is sent with different message semantics, it must be treated as different tasks.
    var taskKey: String {
        switch self {
        case .imageBundle:
            return "image_bundle"
        case .videoBundle:
            return "video_bundle"
        case .singleAsset:
            return "single_asset"
        }
    }
}

// MARK: - Upload Prepared Payload

/// Main resource preparation result held by a single upload task.
/// Plaintext and encrypted prepared structures are stored separately so the execution stage does not depend on invalid fields.
enum FileUploadPreparedPayload {
    case encrypted(UploadPreparedAsset)
    case plain(PlainUploadPreparedAsset)

    var sourceURL: URL {
        switch self {
        case .encrypted(let asset):
            return asset.sourceURL
        case .plain(let asset):
            return asset.sourceURL
        }
    }

    var originalFileHash: String {
        switch self {
        case .encrypted(let asset):
            return asset.originalFileHash
        case .plain(let asset):
            return asset.originalFileHash
        }
    }

    var originalFileSize: UInt64 {
        switch self {
        case .encrypted(let asset):
            return asset.originalFileSize
        case .plain(let asset):
            return asset.fileSize
        }
    }
}

// MARK: - Upload Result

public struct FileUploadResult {
    public let downloadPath: String
    public let thumbnailDownloadPath: String?
    public let fileId: String
    public let originalFileHash: String
    /// 32-byte encryption key (used for message delivery)
    public let fileKey: Data?
}

// MARK: - Upload Progress

public struct FileUploadProgress {
    public let taskId: String
    public let status: FileUploadStatus
    /// 0.0 ~ 1.0
    public let progress: Double
    public let result: FileUploadResult?
    public let error: Error?

    static func pending(taskId: String) -> FileUploadProgress {
        return FileUploadProgress(taskId: taskId, status: .pending, progress: 0, result: nil, error: nil)
    }

    static func uploading(taskId: String, progress: Double) -> FileUploadProgress {
        return FileUploadProgress(taskId: taskId, status: .uploading, progress: progress, result: nil, error: nil)
    }

    static func completed(taskId: String, result: FileUploadResult) -> FileUploadProgress {
        return FileUploadProgress(taskId: taskId, status: .completed, progress: 1, result: result, error: nil)
    }

    static func failed(taskId: String, error: Error) -> FileUploadProgress {
        return FileUploadProgress(taskId: taskId, status: .failed, progress: 0, result: nil, error: error)
    }

    static func cancelled(taskId: String) -> FileUploadProgress {
        return FileUploadProgress(taskId: taskId, status: .cancelled, progress: 0, result: nil, error: FileUploadError.cancelled)
    }
}

// MARK: - Upload Request Handle

/// Upload handle for a single caller.
/// `taskId` locates the reused underlying upload task, and `requestId` isolates caller cancellation.
public struct FileUploadRequestHandle: Hashable, Sendable {
    public let taskId: String
    public let requestId: String
}
