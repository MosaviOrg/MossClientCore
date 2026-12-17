//
//  BaseMultipartUploader.swift
//  MossClientNet
//

import Foundation
import MossClientCore
import MossNostrKit

/// Base class for multipart uploaders.
/// Only holds the state, API calls, cancellation, and part submission logic shared by the plaintext and encrypted pipelines.
class BaseMultipartUploader {
    let keyPair: KeyPair
    let apiService: MossApiService
    let s3Uploader: S3PresignedUploader
    let uploadState = MultipartUploadState()

    /// Upload progress callback (0 ~ 1).
    var onProgress: ((Double) -> Void)?

    init(keyPair: KeyPair) {
        self.keyPair = keyPair
        self.apiService = MossApiService(keyPair: keyPair)
        self.s3Uploader = S3PresignedUploader()
    }

    /// Subclasses build the upload file descriptor according to plaintext or encrypted rules.
    func buildUploadDescriptor(totalParts: Int) -> MultipartUploadFileDescriptor {
        preconditionFailure("Subclasses must override buildUploadDescriptor(totalParts:)")
    }

    /// Confirms that the original file recorded in the prepared stage is still readable.
    func validateSourceFileExists(_ sourceURL: URL) throws {
        guard FileManager.default.fileExists(atPath: sourceURL.path) else {
            logError("\(sourceURL.path) file does not exist")
            throw MultipartUploadError.fileNotFound
        }
    }

    /// Cancels the upload.
    func cancel() async {
        await uploadState.cancel(with: MultipartUploadError.cancelled)
    }

    /// Checks both Swift Task cancellation and upload state cancellation.
    func checkCancelled() async throws {
        if Task.isCancelled {
            await uploadState.cancel(with: MultipartUploadError.cancelled)
            throw MultipartUploadError.cancelled
        }
        try await uploadState.checkCancelled()
    }

    /// Calls the check API to see whether the file already exists.
    func checkUpload(fileId: String) async throws -> UploadCheckResult {
        let params = UploadCheckParameters(fileId: fileId)
        return try await apiService.checkUpload(params: params)
    }

    /// Initializes the multipart upload and obtains presigned URLs.
    func initUpload(
        descriptor: MultipartUploadFileDescriptor
    ) async throws -> UploadInitResult {
        let params = UploadInitParameters(
            fileId: descriptor.fileId,
            fileName: descriptor.gatewayEncodedFileName,
            fileSize: descriptor.fileSize,
            contentType: descriptor.contentType,
            partSize: descriptor.partSize
        )
        return try await apiService.initUpload(params: params)
    }

    /// Calls the complete API after all parts are uploaded.
    func completeUpload(fileId: String) async throws -> UploadCompleteResult {
        let params = UploadCompleteParameters(fileId: fileId)
        return try await apiService.completeUpload(params: params)
    }

    /// Runs the common multipart upload flow; subclasses are only responsible for building part data and assembling the result.
    func runMultipartUpload(
        descriptor: MultipartUploadFileDescriptor,
        uploadParts: (UploadInitResult) async throws -> Void
    ) async throws -> String {
        try validateSourceFileExists(descriptor.sourceURL)
        try await checkCancelled()

        let checkResult = try await checkUpload(fileId: descriptor.fileId)
        try await checkCancelled()
        if checkResult.exists, let downloadPath = checkResult.downloadPath {
            logInfo("File fileId=\(descriptor.fileId) already exists, instant upload succeeded")
            onProgress?(1)
            try await checkCancelled()
            return downloadPath
        }

        try await checkCancelled()
        let initResult = try await initUpload(descriptor: descriptor)
        try await checkCancelled()
        await applyResumeProgress(initResult: initResult)
        try await checkCancelled()

        do {
            try await checkCancelled()
            try await uploadParts(initResult)
            try await checkCancelled()
        } catch {
            logError("File fileId=\(descriptor.fileId) upload failed: \(error)")
            await uploadState.cancel(with: error)
            throw error
        }

        try await checkCancelled()
        let completeResult = try await completeUpload(fileId: descriptor.fileId)
        try await checkCancelled()
        return completeResult.downloadPath
    }

    /// Restores the part state confirmed by the server and syncs the initial progress to the UI.
    func applyResumeProgress(initResult: UploadInitResult) async {
        if let completedParts = initResult.completedParts {
            await uploadState.setCompletedChunks(completedParts)
        }

        guard initResult.totalParts > 0 else {
            return
        }

        let completedCount = initResult.completedParts?.count ?? 0
        onProgress?(Double(completedCount) / Double(initResult.totalParts))
    }

    /// Marks a part as uploaded and syncs the overall upload progress.
    func finishUploadTask(partNumber: Int, totalParts: Int) async {
        await uploadState.removeUploadingPart(partNumber)
        await uploadState.addCompletedChunk(partNumber)

        let totalCompleted = await uploadState.getCompletedCount()
        logInfo("Part [\(partNumber)/\(totalParts)] uploaded, completed=\(totalCompleted)/\(totalParts)")

        onProgress?(Double(totalCompleted) / Double(totalParts))
    }

    /// Adds an S3 part upload task to the task group.
    func addUploadTask(
        _ request: MultipartUploadPartRequest,
        to group: inout ThrowingTaskGroup<Int, Error>
    ) async throws {
        try await checkCancelled()
        await uploadState.addUploadingPart(request.partNumber)

        group.addTask {
            do {
                try Task.checkCancellation()
                try await self.s3Uploader.uploadPart(url: request.urlInfo.url, data: request.uploadData)
                try Task.checkCancellation()
                return request.partNumber
            } catch is CancellationError {
                throw MultipartUploadError.cancelled
            } catch {
                self.logError("\(request.failureMessagePrefix) [\(request.partNumber)/\(request.totalParts)] upload failed: \(error)")
                throw MultipartUploadError.uploadFailed("\(request.failureMessagePrefix) [\(request.partNumber)/\(request.totalParts)] upload failed: \(error)")
            }
        }
    }

    /// Controls the concurrent upload window for multipart parts.
    /// Subclasses build plaintext or encrypted upload requests from the presigned URL.
    func uploadMultipartParts(
        pendingUrls: [PresignedURLInfo],
        totalParts: Int,
        buildRequest: (PresignedURLInfo) async throws -> MultipartUploadPartRequest
    ) async throws {
        let maxConcurrent = try FileUploadEnvironment.requiredConfiguration()
            .multipartConcurrentCountPerFile
        try await withThrowingTaskGroup(of: Int.self) { group in
            try await checkCancelled()
            var pendingIndex = 0

            while true {
                try await checkCancelled()
                let uploadingCount = await uploadState.getUploadingCount()

                if uploadingCount < maxConcurrent && pendingIndex < pendingUrls.count {
                    let urlInfo = pendingUrls[pendingIndex]
                    pendingIndex += 1

                    try await checkCancelled()
                    let request = try await buildRequest(urlInfo)
                    try await checkCancelled()
                    try await addUploadTask(request, to: &group)
                    continue
                }

                if pendingIndex >= pendingUrls.count && uploadingCount == 0 {
                    break
                }

                if let completedPartNumber = try await group.next() {
                    try await checkCancelled()
                    await finishUploadTask(partNumber: completedPartNumber, totalParts: totalParts)
                }
            }
        }
    }

    func logInfo(_ message: String) {
        MSLogger.info("🧱🧱🧱 BaseMultipartUploader: \(message)", category: .network)
    }

    func logError(_ message: String) {
        MSLogger.error("🧱🧱🧱 BaseMultipartUploader: \(message)", category: .network)
    }
}
