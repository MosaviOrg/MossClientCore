//
//  FileUploadService+Preparation.swift
//  MossClientNet
//

import Foundation
import UniformTypeIdentifiers

extension FileUploadService {
    /// Generates a unified upload preparation result for a single physical file.
    /// The result caches the original hash, original size, encryption derivation parameters, and encrypted size for reuse across the upload pipeline.
    /// The main video uses a separate `cryptoChunkSize`; other types keep the encryption chunk the same as the upload part by default.
    func prepareUploadAsset(
        fileURL: URL,
        executionKind: FileUploadExecutionKind,
        configuration: FileUploadEnvironment.Configuration
    ) throws -> UploadPreparedAsset {
        let cryptoChunkSize: UInt64
        switch executionKind {
        case .videoBundle:
            cryptoChunkSize = configuration.videoCryptoChunkSize
        case .imageBundle, .singleAsset:
            cryptoChunkSize = configuration.uploadPartSize
        }

        return try UploadPreparedAsset.prepare(
            fileURL: fileURL,
            configuration: configuration,
            cryptoChunkSize: cryptoChunkSize
        )
    }

    /// Generates the preparation result for a plaintext upload.
    /// The plaintext pipeline only caches the source file hash, size, and upload part configuration, without generating encryption derivation fields.
    func preparePlainUploadAsset(
        fileURL: URL,
        configuration: FileUploadEnvironment.Configuration
    ) throws -> PlainUploadPreparedAsset {
        return try PlainUploadPreparedAsset.prepare(
            fileURL: fileURL,
            configuration: configuration
        )
    }

    /// Prepares the main resource according to the plaintext/encrypted upload mode.
    func prepareUploadPayload(
        fileURL: URL,
        executionKind: FileUploadExecutionKind,
        encryption: FileUploadEncryption,
        configuration: FileUploadEnvironment.Configuration
    ) throws -> FileUploadPreparedPayload {
        switch encryption {
        case .encrypted:
            return .encrypted(
                try prepareUploadAsset(
                    fileURL: fileURL,
                    executionKind: executionKind,
                    configuration: configuration
                )
            )
        case .plain:
            return .plain(
                try preparePlainUploadAsset(
                    fileURL: fileURL,
                    configuration: configuration
                )
            )
        }
    }

    func selectStrategy(
        fileSize: UInt64,
        configuration: FileUploadEnvironment.Configuration
    ) -> FileUploadStrategy {
        if fileSize > configuration.uploadPartSize {
            return .chunked
        }
        return .normal
    }

    /// Determines the current task's behavior from the execution kind passed in by the upper layer.
    /// If a chat message explicitly passes `.singleAsset`, it must use single-file upload even if the underlying file is an image or video.
    func resolveExecutionKind(
        for fileURL: URL,
        executionKind: FileUploadExecutionKind?
    ) -> FileUploadExecutionKind {
        if let executionKind {
            return executionKind
        }

        return detectExecutionKind(for: fileURL)
    }

    /// Without explicit message semantics, falls back to inference based on the file extension.
    /// This is mainly for debug or non-chat callers and keeps the existing behavior unchanged.
    func detectExecutionKind(for fileURL: URL) -> FileUploadExecutionKind {
        guard let type = UTType(filenameExtension: fileURL.pathExtension.lowercased()) else {
            return .singleAsset
        }
        if type.conforms(to: .image) {
            return .imageBundle
        }
        if type.conforms(to: .movie) || type.conforms(to: .video) {
            return .videoBundle
        }
        return .singleAsset
    }

    /// Generates the deduplicated task ID.
    /// If the same source file is sent with a different upload execution kind, the same task must not be reused.
    func buildTaskId(
        originalFileHash: String,
        executionKind: FileUploadExecutionKind,
        encryption: FileUploadEncryption
    ) -> String {
        return "\(originalFileHash)|\(executionKind.taskKey)|\(encryption.taskKey)"
    }
}
