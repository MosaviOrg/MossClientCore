//
//  FileUploadEnvironment.swift
//  MossClientNet
//

import Foundation

/// Host configuration entry point for the file upload module.
public enum FileUploadEnvironment {
    /// Runtime parameters used throughout the upload module.
    public struct Configuration {
        /// Chunk size used when encrypting video files.
        public let videoCryptoChunkSize: UInt64
        /// Part size for multipart uploads.
        public let uploadPartSize: UInt64
        /// Number of files allowed to upload concurrently for regular uploads.
        public let normalUploadConcurrentCount: Int
        /// Number of files allowed to upload concurrently for multipart uploads.
        public let chunkedUploadConcurrentCount: Int
        /// Number of parts allowed to upload concurrently for a single file.
        public let multipartConcurrentCountPerFile: Int
        public init(
            videoCryptoChunkSize: UInt64,
            uploadPartSize: UInt64,
            normalUploadConcurrentCount: Int,
            chunkedUploadConcurrentCount: Int,
            multipartConcurrentCountPerFile: Int
        ) {
            self.videoCryptoChunkSize = videoCryptoChunkSize
            self.uploadPartSize = uploadPartSize
            self.normalUploadConcurrentCount = normalUploadConcurrentCount
            self.chunkedUploadConcurrentCount = chunkedUploadConcurrentCount
            self.multipartConcurrentCountPerFile = multipartConcurrentCountPerFile
        }
    }

    private(set) static var configuration: Configuration?

    public static func configure(configuration: Configuration) {
        self.configuration = configuration
    }
}

enum FileUploadEnvironmentError: LocalizedError {
    case missingConfiguration

    var errorDescription: String? {
        switch self {
        case .missingConfiguration:
            return "File upload configuration is missing"
        }
    }
}

extension FileUploadEnvironment {
    static func requiredConfiguration() throws -> Configuration {
        guard let configuration else {
            throw FileUploadEnvironmentError.missingConfiguration
        }
        return configuration
    }
}
