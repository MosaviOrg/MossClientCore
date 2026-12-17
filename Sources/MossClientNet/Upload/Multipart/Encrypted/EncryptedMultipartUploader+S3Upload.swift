//
//  EncryptedMultipartUploader+S3Upload.swift
//  MossClientNet
//

import Foundation
import MossClientCore

extension EncryptedMultipartUploader {
    /// Context shared by a single encrypted part upload pipeline.
    private struct EncryptedPartUploadContext {
        let partPlansByNumber: [Int: EncryptedMultipartPartPlan]
        let chunkedFile: ChunkedFileReader
        let encryptor: FileChunkEncryptor
        let prepareResult: FileEncryptionPrepareResult
        let headerData: Data

        var totalParts: Int {
            return partPlansByNumber.count
        }
    }

    /// Uploads encrypted parts to S3 concurrently.
    /// The first upload part has the Header prepended; a single upload part may contain several consecutive encrypted chunks.
    func uploadEncryptedPartsConcurrently(
        prepareResult: FileEncryptionPrepareResult,
        encryptor: FileChunkEncryptor,
        partPlans: [EncryptedMultipartPartPlan],
        initResult: UploadInitResult
    ) async throws {
        let totalParts = partPlans.count
        try await checkCancelled()
        guard initResult.totalParts == totalParts else {
            throw MultipartUploadError.uploadPlanMismatch(
                expected: totalParts,
                actual: initResult.totalParts
            )
        }

        let headerData = prepareResult.header.toData()
        let partPlansByNumber = Dictionary(uniqueKeysWithValues: partPlans.map { ($0.partNumber, $0) })

        let chunkedFile = ChunkedFileReader(chunkSize: prepareResult.chunkSize)
        try chunkedFile.openFile(
            fileURL: config.preparedAsset.sourceURL,
            totalChunks: prepareResult.totalChunks
        )
        defer { chunkedFile.closeFile() }

        let context = EncryptedPartUploadContext(
            partPlansByNumber: partPlansByNumber,
            chunkedFile: chunkedFile,
            encryptor: encryptor,
            prepareResult: prepareResult,
            headerData: headerData
        )

        try await uploadMultipartParts(
            pendingUrls: initResult.presignedUrls,
            totalParts: totalParts
        ) { [self] urlInfo in
            try await buildEncryptedPartUploadRequest(
                urlInfo: urlInfo,
                context: context
            )
        }
    }

    /// Reads and encrypts the data for a single part, then hands it to the parent class to submit to S3.
    private func buildEncryptedPartUploadRequest(
        urlInfo: PresignedURLInfo,
        context: EncryptedPartUploadContext
    ) async throws -> MultipartUploadPartRequest {
        try await checkCancelled()
        guard let plan = context.partPlansByNumber[urlInfo.partNumber] else {
            throw MultipartUploadError.uploadPlanMissing(partNumber: urlInfo.partNumber)
        }

        // One upload part may be composed of several consecutive encrypted chunks.
        // Read and encrypt chunk by chunk according to the plan, then concatenate them into the final upload data.
        try await checkCancelled()
        let uploadData = try buildUploadData(
            for: plan,
            from: context.chunkedFile,
            encryptor: context.encryptor,
            prepareResult: context.prepareResult,
            headerData: context.headerData
        )
        try await checkCancelled()

        logInfo("Start uploading encrypted part [\(urlInfo.partNumber)/\(context.totalParts)], chunkRange=\(chunkRangeDescription(plan.chunkRange)), size=\(uploadData.count) bytes")
        return MultipartUploadPartRequest(
            partNumber: urlInfo.partNumber,
            uploadData: uploadData,
            urlInfo: urlInfo,
            totalParts: context.totalParts,
            failureMessagePrefix: "Encrypted part"
        )
    }

    /// Builds the final upload data according to the upload plan.
    /// Only the first upload part has the file Header prepended; the other parts contain only ciphertext chunks.
    private func buildUploadData(
        for plan: EncryptedMultipartPartPlan,
        from chunkedFile: ChunkedFileReader,
        encryptor: FileChunkEncryptor,
        prepareResult: FileEncryptionPrepareResult,
        headerData: Data
    ) throws -> Data {
        var uploadData = Data()
        uploadData.reserveCapacity(Int(plan.estimatedSize))

        if plan.includesHeader {
            uploadData.append(headerData)
        }

        if let chunkRange = plan.chunkRange {
            for chunkIndex in chunkRange {
                try checkTaskCancelled()
                let chunkInfo = try readChunk(from: chunkedFile, at: chunkIndex)
                try checkTaskCancelled()
                let encryptedChunk = try encryptor.encryptChunk(
                    plaintext: chunkInfo.data,
                    fileKey: prepareResult.fileKey,
                    baseNonce: prepareResult.baseNonce,
                    chunkIndex: UInt32(chunkIndex)
                )
                try checkTaskCancelled()
                uploadData.append(encryptedChunk.combined)
            }
        }

        return uploadData
    }

    /// Reads the chunk at the given index (thread-safe).
    private func readChunk(from chunkedFile: ChunkedFileReader, at index: Int) throws -> FileChunkInfo {
        chunkFileLock.lock()
        defer { chunkFileLock.unlock() }
        return try chunkedFile.readChunk(at: index)
    }

    private func chunkRangeDescription(_ range: ClosedRange<Int>?) -> String {
        guard let range else {
            return "header-only"
        }
        return "\(range.lowerBound)...\(range.upperBound)"
    }

    /// The synchronous encrypt/read path can only check the Swift Task cancellation state.
    private func checkTaskCancelled() throws {
        if Task.isCancelled {
            throw MultipartUploadError.cancelled
        }
    }
}
