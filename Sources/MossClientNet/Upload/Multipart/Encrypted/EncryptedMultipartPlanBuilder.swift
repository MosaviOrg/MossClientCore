//
//  EncryptedMultipartPlanBuilder.swift
//  MossClientNet
//

import Foundation
import MossClientCore

/// Local execution plan for a single upload part.
/// One upload part covers several encrypted chunks in order; only the first part has the Header prepended.
struct EncryptedMultipartPartPlan {
    let partNumber: Int
    let chunkRange: ClosedRange<Int>?
    let includesHeader: Bool
    let estimatedSize: UInt64
}

/// Generates the final multipart upload plan from the encrypted chunk information.
struct EncryptedMultipartPlanBuilder {
    private let uploadPartSize: UInt64

    init(uploadPartSize: UInt64) {
        self.uploadPartSize = uploadPartSize
    }

    /// Derives the actual upload part plan in advance from the encrypted chunk sizes.
    /// Does not read the file contents; instead uses `uploadPartSize / cryptoChunkSize`
    /// to compute "how many encrypted chunks one upload part needs", then groups consecutive chunks by that fixed count.
    func buildPlans(prepareResult: FileEncryptionPrepareResult) -> [EncryptedMultipartPartPlan] {
        let headerSize: UInt64 = 32
        let chunksPerPart = max(Int(uploadPartSize / prepareResult.chunkSize), 1)
        var plans: [EncryptedMultipartPartPlan] = []

        // Group consecutive encrypted chunks by a fixed count.
        // For example, with uploadPartSize=5MB and cryptoChunkSize=1MB, each upload part maps to 5 encrypted chunks.
        var startIndex = 0
        while startIndex < prepareResult.totalChunks {
            let endIndex = min(startIndex + chunksPerPart - 1, prepareResult.totalChunks - 1)
            let chunkRange = startIndex...endIndex
            let includesHeader = plans.isEmpty
            plans.append(
                EncryptedMultipartPartPlan(
                    partNumber: plans.count + 1,
                    chunkRange: chunkRange,
                    includesHeader: includesHeader,
                    estimatedSize: estimatedPartSize(
                        chunkRange: chunkRange,
                        originalSize: prepareResult.originalSize,
                        cryptoChunkSize: prepareResult.chunkSize,
                        headerSize: includesHeader ? headerSize : 0
                    )
                )
            )
            startIndex = endIndex + 1
        }

        // Support empty files: the remote file must keep at least the Header so the downloader can initialize decryption.
        if plans.isEmpty {
            plans.append(
                EncryptedMultipartPartPlan(
                    partNumber: 1,
                    chunkRange: nil,
                    includesHeader: true,
                    estimatedSize: headerSize
                )
            )
        }

        return plans
    }

    /// Computes the estimated byte count of a single upload part, used to preallocate `Data` capacity.
    /// Sums the sizes of every encrypted chunk covered by the part and adds the Header when needed.
    private func estimatedPartSize(
        chunkRange: ClosedRange<Int>,
        originalSize: UInt64,
        cryptoChunkSize: UInt64,
        headerSize: UInt64
    ) -> UInt64 {
        var totalSize = headerSize
        for chunkIndex in chunkRange {
            totalSize += encryptedChunkPayloadSize(
                at: chunkIndex,
                originalSize: originalSize,
                cryptoChunkSize: cryptoChunkSize
            )
        }
        return totalSize
    }

    /// Computes the byte size of a single encrypted chunk in the final remote file.
    /// Each chunk is `ciphertext + 16-byte GCM tag`; only the Header is placed separately at the start of the file.
    private func encryptedChunkPayloadSize(
        at chunkIndex: Int,
        originalSize: UInt64,
        cryptoChunkSize: UInt64
    ) -> UInt64 {
        let gcmTagSize: UInt64 = 16
        let offset = UInt64(chunkIndex) * cryptoChunkSize
        guard offset < originalSize else {
            return gcmTagSize
        }

        let remainingSize = originalSize - offset
        let currentChunkSize = min(cryptoChunkSize, remainingSize)
        return currentChunkSize + gcmTagSize
    }
}
