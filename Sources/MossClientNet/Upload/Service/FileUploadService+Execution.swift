//
//  FileUploadService+Execution.swift
//  MossClientNet
//

import Foundation

extension FileUploadService {
    /// Performs a regular upload.
    /// Note: This method runs inside the FileUploadQueue Task closure; task is passed across threads.
    func performNormalUpload(task: FileUploadTask) async throws -> FileUploadResult {
        logInfo("Start regular upload: \(task.fileURL.lastPathComponent)")
        return try await performManagedUpload(task: task)
    }

    /// Performs a multipart upload.
    /// Note: This method runs inside the FileUploadQueue Task closure; task is passed across threads.
    func performChunkedUpload(task: FileUploadTask) async throws -> FileUploadResult {
        logInfo("Start multipart upload: \(task.fileURL.lastPathComponent), size: \(task.fileSize) bytes")
        return try await performManagedUpload(task: task)
    }

    /// Performs the upload of a single logical task.
    /// The task initialization stage has already prepared the main resource's prepared result and locked in the execution kind for the message semantics.
    /// The kind is not re-inferred from the file extension here, to prevent images/videos with `.file` semantics from going through composite upload.
    func performManagedUpload(task: FileUploadTask) async throws -> FileUploadResult {
        do {
            try task.checkCancelled()
            task.updateProgress(0)
            try task.checkCancelled()
            let uploadResult: FileUploadResult

            switch task.executionKind {
            case .imageBundle:
                uploadResult = try await uploadImageBundle(task: task)
            case .videoBundle:
                uploadResult = try await uploadVideoBundle(task: task)
            case .singleAsset:
                uploadResult = try await uploadSingleAsset(task: task)
            }

            try task.checkCancelled()
            task.complete(with: uploadResult)
            // task.fileURL is the local URL of the original file, i.e. the local file for extra.media.localPath, which may be an image, video, voice, or file
            // To avoid re-downloading from the network, the original file is not deleted after upload; the external caller decides whether to clean it up.
            // cleanupTempFileIfNeeded(task.fileURL)
            cleanupTask(taskId: task.id)

            logInfo("Upload completed: \(uploadResult.downloadPath), task ID: \(task.id)")
            return uploadResult
        } catch {
            task.fail(with: error)
            cleanupTask(taskId: task.id)
            throw error
        }
    }

    /// Uploads an image bundle.
    /// Uploads both the original image and the thumbnail internally; the caller only receives the unified main resource result.
    func uploadImageBundle(task: FileUploadTask) async throws -> FileUploadResult {
        switch task.preparedPayload {
        case .encrypted(let preparedAsset):
            let bundleUploader = EncryptedMediaBundleUploader(
                keyPair: task.userKeyPair,
                mainPreparedAsset: preparedAsset,
                kind: .image
            )
            bundleUploader.onProgress = { [weak task] progress in
                task?.updateProgress(progress)
            }
            try task.checkCancelled()
            let result = try await bundleUploader.upload()
            try task.checkCancelled()
            return buildEncryptedUploadResult(from: result)
        case .plain(let preparedAsset):
            let bundleUploader = PlainMediaBundleUploader(
                keyPair: task.userKeyPair,
                mainPreparedAsset: preparedAsset,
                kind: .image
            )
            bundleUploader.onProgress = { [weak task] progress in
                task?.updateProgress(progress)
            }
            try task.checkCancelled()
            let result = try await bundleUploader.upload()
            try task.checkCancelled()
            return buildPlainUploadResult(from: result)
        }
    }

    /// Uploads a video bundle.
    /// Uploads both the main video and the cover internally, and folds the cover URL into the unified result.
    func uploadVideoBundle(task: FileUploadTask) async throws -> FileUploadResult {
        switch task.preparedPayload {
        case .encrypted(let preparedAsset):
            let bundleUploader = EncryptedMediaBundleUploader(
                keyPair: task.userKeyPair,
                mainPreparedAsset: preparedAsset,
                kind: .video
            )
            bundleUploader.onProgress = { [weak task] progress in
                task?.updateProgress(progress)
            }
            try task.checkCancelled()
            let result = try await bundleUploader.upload()
            try task.checkCancelled()
            return buildEncryptedUploadResult(from: result)
        case .plain(let preparedAsset):
            let bundleUploader = PlainMediaBundleUploader(
                keyPair: task.userKeyPair,
                mainPreparedAsset: preparedAsset,
                kind: .video
            )
            bundleUploader.onProgress = { [weak task] progress in
                task?.updateProgress(progress)
            }
            try task.checkCancelled()
            let result = try await bundleUploader.upload()
            try task.checkCancelled()
            return buildPlainUploadResult(from: result)
        }
    }

    /// Uploads a single physical file without auxiliary resources.
    /// Both file and voice messages take this path; small and large files are handled by the current task's uploader.
    func uploadSingleAsset(task: FileUploadTask) async throws -> FileUploadResult {
        switch task.preparedPayload {
        case .encrypted(let preparedAsset):
            return try await uploadEncryptedSingleAsset(task: task, preparedAsset: preparedAsset)
        case .plain(let preparedAsset):
            return try await uploadPlainSingleAsset(task: task, preparedAsset: preparedAsset)
        }
    }

    private func uploadEncryptedSingleAsset(
        task: FileUploadTask,
        preparedAsset: UploadPreparedAsset
    ) async throws -> FileUploadResult {
        let config = EncryptedMultipartUploader.Config(
            keyPair: task.userKeyPair,
            preparedAsset: preparedAsset
        )
        let multipartUploader = EncryptedMultipartUploader(config)
        multipartUploader.onProgress = { [weak task] progress in
            task?.updateProgress(progress)
        }

        try task.checkCancelled()
        let responseData = try await multipartUploader.upload()
        try task.checkCancelled()

        return FileUploadResult(
            downloadPath: responseData.downloadPath,
            thumbnailDownloadPath: nil,
            fileId: responseData.fileId,
            originalFileHash: responseData.originalFileHash,
            fileKey: responseData.fileKey
        )
    }

    private func uploadPlainSingleAsset(
        task: FileUploadTask,
        preparedAsset: PlainUploadPreparedAsset
    ) async throws -> FileUploadResult {
        let config = PlainMultipartUploader.Config(
            keyPair: task.userKeyPair,
            preparedAsset: preparedAsset
        )
        let multipartUploader = PlainMultipartUploader(config)
        multipartUploader.onProgress = { [weak task] progress in
            task?.updateProgress(progress)
        }

        try task.checkCancelled()
        let responseData = try await multipartUploader.upload()
        try task.checkCancelled()

        return FileUploadResult(
            downloadPath: responseData.downloadPath,
            thumbnailDownloadPath: nil,
            fileId: responseData.fileId,
            originalFileHash: responseData.originalFileHash,
            fileKey: nil
        )
    }

    /// Converts the upload result of an image/video bundle into the unified `FileUploadResult`.
    /// Image thumbnails and video covers are both filled in via `thumbnailDownloadPath`.
    func buildEncryptedUploadResult(from result: EncryptedMediaBundleUploadResult) -> FileUploadResult {
        return FileUploadResult(
            downloadPath: result.mainAsset.downloadPath,
            thumbnailDownloadPath: result.attachmentAsset?.downloadPath,
            fileId: result.mainAsset.fileId,
            originalFileHash: result.mainAsset.originalFileHash,
            fileKey: result.mainAsset.fileKey
        )
    }

    /// Converts the upload result of a plaintext image/video bundle into the unified `FileUploadResult`.
    func buildPlainUploadResult(from result: PlainMediaBundleUploadResult) -> FileUploadResult {
        return FileUploadResult(
            downloadPath: result.mainAsset.downloadPath,
            thumbnailDownloadPath: result.attachmentAsset?.downloadPath,
            fileId: result.mainAsset.fileId,
            originalFileHash: result.mainAsset.originalFileHash,
            fileKey: nil
        )
    }
}
