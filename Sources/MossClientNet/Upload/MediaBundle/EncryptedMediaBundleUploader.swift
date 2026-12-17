//
//  EncryptedMediaBundleUploader.swift
//  MossClientNet
//

import MossNostrKit

/// Result of a single "composite upload" for one encrypted image or video message.
struct EncryptedMediaBundleUploadResult {
    let kind: MediaBundleUploadKind
    /// Upload result of the main resource: the original image for image, the original video for video.
    let mainAsset: EncryptedMultipartUploadResult
    /// Upload result of the auxiliary resource: the thumbnail for image, the cover for video.
    let attachmentAsset: EncryptedMultipartUploadResult?
}

/// Manages the composite upload of encrypted image/video messages.
/// Uploads the main resource first, then the thumbnail or cover, and combines both uploads into a single progress.
final class EncryptedMediaBundleUploader: MediaBundleUploader {
    /// User key used for upload API authentication.
    private let keyPair: KeyPair
    /// Upload preparation result of the main resource: the original image for images, the original video for videos.
    private let mainPreparedAsset: UploadPreparedAsset

    init(
        keyPair: KeyPair,
        mainPreparedAsset: UploadPreparedAsset,
        kind: MediaBundleUploadKind
    ) {
        self.keyPair = keyPair
        self.mainPreparedAsset = mainPreparedAsset
        super.init(kind: kind)
    }

    /// Performs the full encrypted upload.
    /// The order is fixed: main resource -> thumbnail/cover. Returns a success result only if both succeed.
    func upload() async throws -> EncryptedMediaBundleUploadResult {
        try checkCancelled()
        let mainUploader = EncryptedMultipartUploader(
            .init(keyPair: keyPair, preparedAsset: mainPreparedAsset)
        )

        let progressState = ProgressState()
        mainUploader.onProgress = { [weak self] progress in
            Task { [weak self] in
                await progressState.setMainProgress(progress)
                let aggregated = await progressState.progress
                self?.onProgress?(aggregated)
            }
        }

        let mainResult = try await mainUploader.upload()
        try checkCancelled()
        await progressState.setMainProgress(1)
        onProgress?(await progressState.progress)
        try checkCancelled()

        let attachmentResult: EncryptedMultipartUploadResult?
        if try shouldUploadAttachment(for: mainPreparedAsset.sourceURL) {
            attachmentResult = try await uploadAttachment(
                mainResult: mainResult,
                state: progressState
            )
        } else {
            // GIF images only upload the main resource; progress is filled to completion directly.
            await progressState.setAttachmentProgress(1)
            attachmentResult = nil
        }
        onProgress?(1)
        return EncryptedMediaBundleUploadResult(
            kind: kind,
            mainAsset: mainResult,
            attachmentAsset: attachmentResult
        )
    }

    /// Generates and uploads the encrypted auxiliary resource.
    private func uploadAttachment(
        mainResult: EncryptedMultipartUploadResult,
        state: ProgressState
    ) async throws -> EncryptedMultipartUploadResult {
        try checkCancelled()
        let attachmentURL = try generateAttachment(from: mainPreparedAsset.sourceURL)
        defer { cleanupTempFile(attachmentURL) }
        try checkCancelled()

        let uploadId = mainResult.fileId + "_thumb"
        let displayName = attachmentDisplayName(
            sourceURL: mainPreparedAsset.sourceURL,
            attachmentURL: attachmentURL
        )
        let configuration = try FileUploadEnvironment.requiredConfiguration()
        let attachmentPreparedAsset = try UploadPreparedAsset.prepare(
            fileURL: attachmentURL,
            configuration: configuration,
            uploadIdentifier: uploadId,
            fileKeyOverride: mainResult.fileKey,
            displayFileName: displayName
        )
        let attachmentUploader = EncryptedMultipartUploader(
            .init(keyPair: keyPair, preparedAsset: attachmentPreparedAsset)
        )

        try checkCancelled()
        let result = try await attachmentUploader.upload()
        try checkCancelled()
        await state.setAttachmentProgress(1)
        return result
    }
}
