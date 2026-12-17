//
//  FileUploadError.swift
//  MossClientNet
//

import Foundation

public enum FileUploadError: LocalizedError {
    case fileNotFound
    case fileHashFailed
    case fileSizeUnavailable
    case invalidKeyPair
    case invalidMedia
    case uploadFailed(String)
    case cancelled
    case missingInstance
    case missingResponseData
    case unknown

    public var errorDescription: String? {
        switch self {
        case .fileNotFound:
            return "File not found"
        case .fileHashFailed:
            return "Failed to calculate file hash"
        case .fileSizeUnavailable:
            return "Unable to get file size"
        case .invalidKeyPair:
            return "Invalid key pair"
        case .invalidMedia:
            return "Invalid media"
        case .uploadFailed(let message):
            return "Upload failed: \(message)"
        case .cancelled:
            return "Upload cancelled"
        case .missingInstance:
            return "Missing instance"
        case .missingResponseData:
            return "Missing response data"
        case .unknown:
            return "Unknown error"
        }
    }
}
