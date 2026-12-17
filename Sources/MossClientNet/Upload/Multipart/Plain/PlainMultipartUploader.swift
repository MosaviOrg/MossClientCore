//
//  PlainMultipartUploader.swift
//  MossClientNet
//

import Foundation
import MossClientCore
import MossNostrKit

/// Plaintext S3 multipart uploader.
/// This uploader only uploads the original file bytes; it does not generate an encryption Header or perform AES-GCM.
class PlainMultipartUploader: BaseMultipartUploader {
    struct Config {
        let keyPair: KeyPair
        let preparedAsset: PlainUploadPreparedAsset
    }

    private let config: Config
    private let fileReadLock = NSLock()

    init(_ config: Config) {
        self.config = config
        super.init(keyPair: config.keyPair)
    }

    func upload() async throws -> PlainMultipartUploadResult {
        let descriptor = buildUploadDescriptor(totalParts: config.preparedAsset.totalParts)
        let downloadPath = try await runMultipartUpload(descriptor: descriptor) { [self] initResult in
            try await uploadPlainPartsConcurrently(initResult: initResult)
        }
        return buildUploadResult(downloadPath: downloadPath)
    }

    private func buildUploadResult(downloadPath: String) -> PlainMultipartUploadResult {
        return PlainMultipartUploadResult(
            downloadPath: downloadPath,
            fileId: config.preparedAsset.fileId,
            originalFileHash: config.preparedAsset.originalFileHash,
            totalParts: config.preparedAsset.totalParts
        )
    }

    override func buildUploadDescriptor(totalParts: Int) -> MultipartUploadFileDescriptor {
        return MultipartUploadFileDescriptor(
            fileId: config.preparedAsset.fileId,
            fileName: config.preparedAsset.displayFileName,
            fileSize: config.preparedAsset.fileSize,
            contentType: config.preparedAsset.contentType,
            partSize: config.preparedAsset.uploadPartSize,
            sourceURL: config.preparedAsset.sourceURL,
            totalParts: totalParts
        )
    }

    private func uploadPlainPartsConcurrently(
        initResult: UploadInitResult
    ) async throws {
        let totalParts = config.preparedAsset.totalParts
        guard initResult.totalParts == totalParts else {
            throw MultipartUploadError.uploadPlanMismatch(expected: totalParts, actual: initResult.totalParts)
        }

        let plans = PlainMultipartPlanBuilder(uploadPartSize: config.preparedAsset.uploadPartSize)
            .buildPlans(fileSize: config.preparedAsset.fileSize)
        let plansByNumber = Dictionary(uniqueKeysWithValues: plans.map { ($0.partNumber, $0) })

        try await uploadMultipartParts(
            pendingUrls: initResult.presignedUrls,
            totalParts: totalParts
        ) { [self] urlInfo in
            try await checkCancelled()
            guard let plan = plansByNumber[urlInfo.partNumber] else {
                throw MultipartUploadError.uploadPlanMissing(partNumber: urlInfo.partNumber)
            }

            try await checkCancelled()
            let uploadData = try readPlainPart(plan)
            try await checkCancelled()
            return MultipartUploadPartRequest(
                partNumber: urlInfo.partNumber,
                uploadData: uploadData,
                urlInfo: urlInfo,
                totalParts: totalParts,
                failureMessagePrefix: "Plaintext part"
            )
        }
    }

    private func readPlainPart(_ plan: PlainMultipartPartPlan) throws -> Data {
        try checkTaskCancelled()
        guard plan.length > 0 else {
            return Data()
        }

        fileReadLock.lock()
        defer { fileReadLock.unlock() }

        let fileHandle = try FileHandle(forReadingFrom: config.preparedAsset.sourceURL)
        defer { try? fileHandle.close() }
        try fileHandle.seek(toOffset: plan.offset)
        guard let data = try fileHandle.read(upToCount: Int(plan.length)) else {
            throw ChunkedFileReaderError.readFailed
        }
        try checkTaskCancelled()
        return data
    }

    /// The synchronous read path can only check the Swift Task cancellation state.
    private func checkTaskCancelled() throws {
        if Task.isCancelled {
            throw MultipartUploadError.cancelled
        }
    }

    override func logInfo(_ message: String) {
        MSLogger.info("🧱🧱🧱 PlainMultipartUploader: \(message)", category: .network)
    }

    override func logError(_ message: String) {
        MSLogger.error("🧱🧱🧱 PlainMultipartUploader: \(message)", category: .network)
    }
}
