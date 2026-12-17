//
//  EncryptedMultipartUploader.swift
//  MossClientNet
//

import Foundation
import MossClientCore

/*
 Usage:
 let preparedAsset = try UploadPreparedAsset.prepare(
     fileURL: URL(fileURLWithPath: "path/to/large/file"),
     configuration: configuration,
     displayFileName: "file.mp4"
 )
 let uploader = EncryptedMultipartUploader(.init(
     keyPair: keyPair,
     preparedAsset: preparedAsset
 ))
 let result = try await uploader.upload()
 */

/// Encrypted multipart uploader for a single physical file.
/// This uploader only consumes an externally prepared `UploadPreparedAsset`
/// and no longer recomputes the file size, file hash, chunk count, or encryption derivation parameters internally.
class EncryptedMultipartUploader: BaseMultipartUploader {
    /// Chunk size used in the encryption stage.
    var cryptoChunkSize: UInt64 {
        return config.preparedAsset.cryptoChunkSize
    }

    /// Part size actually uploaded to the server.
    var uploadPartSize: UInt64 {
        return config.preparedAsset.uploadPartSize
    }

    let config: Config

    /// Lock that protects concurrent reads of file slices.
    let chunkFileLock = NSLock()

    init(_ config: Config) {
        self.config = config
        super.init(keyPair: config.keyPair)
    }

    // MARK: - Public Methods

    /// Performs the complete upload of a single physical file.
    /// Flow: consume the prepared result -> check -> init -> upload encrypted parts -> complete.
    func upload() async throws -> EncryptedMultipartUploadResult {
        let encryptor = FileChunkEncryptor(chunkSize: cryptoChunkSize)
        let prepareResult = config.preparedAsset.encryptionPrepareResult
        let partPlans = EncryptedMultipartPlanBuilder(uploadPartSize: uploadPartSize)
            .buildPlans(prepareResult: prepareResult)
        logInfo("File fileId=\(prepareResult.fileId) encryption prepared: original size=\(prepareResult.originalSize) bytes, chunk count=\(prepareResult.totalChunks)")

        let descriptor = buildUploadDescriptor(totalParts: partPlans.count)
        logInfo("File fileId=\(descriptor.fileId) encrypted file info: encrypted size=\(descriptor.fileSize) bytes")

        let downloadPath = try await runMultipartUpload(descriptor: descriptor) { [self] initResult in
            logInfo("File fileId=\(prepareResult.fileId) initialized, total parts=\(initResult.totalParts), completed=\(initResult.completedParts?.count ?? 0)")
            try await uploadEncryptedPartsConcurrently(
                prepareResult: prepareResult,
                encryptor: encryptor,
                partPlans: partPlans,
                initResult: initResult
            )
            logInfo("File fileId=\(prepareResult.fileId) parts uploaded")
        }
        logInfo("File fileId=\(prepareResult.fileId) upload completed, downloadPath=\(downloadPath)")
        return buildUploadResult(downloadPath: downloadPath, totalParts: partPlans.count)
    }

    // MARK: - Private Methods

    /// Builds the file metadata required by the upload API from the prepared result.
    override func buildUploadDescriptor(totalParts: Int) -> MultipartUploadFileDescriptor {
        return MultipartUploadFileDescriptor(
            fileId: config.preparedAsset.fileId,
            fileName: config.preparedAsset.uploadFileName,
            fileSize: config.preparedAsset.encryptedFileSize,
            contentType: config.preparedAsset.contentType,
            partSize: config.preparedAsset.uploadPartSize,
            sourceURL: config.preparedAsset.sourceURL,
            totalParts: totalParts
        )
    }

    /// Builds the upload result needed by the business layer, avoiding duplicate assignment in the instant-upload and normal completion paths.
    private func buildUploadResult(downloadPath: String, totalParts: Int) -> EncryptedMultipartUploadResult {
        return EncryptedMultipartUploadResult(
            downloadPath: downloadPath,
            fileId: config.preparedAsset.fileId,
            originalFileHash: config.preparedAsset.originalFileHash,
            fileKey: config.preparedAsset.fileKey,
            totalParts: totalParts
        )
    }

    override func logInfo(_ message: String) {
        MSLogger.info("🧱🧱🧱 EncryptedMultipartUploader: \(message)", category: .network)
    }

    override func logError(_ message: String) {
        MSLogger.error("🧱🧱🧱 EncryptedMultipartUploader: \(message)", category: .network)
    }
}
