//
//  EncryptedFileLayout.swift
//  MossClientCore
//

import Foundation

/// A complete encrypted chunk read from an encrypted file.
public struct EncryptedFileChunk {
    /// The zero-based chunk index.
    public let chunkIndex: Int
    /// The combined ciphertext and authentication tag.
    public let data: Data

    public init(chunkIndex: Int, data: Data) {
        self.chunkIndex = chunkIndex
        self.data = data
    }
}

/// Describes the layout of a contiguous range of chunks in an encrypted file.
public struct EncryptedFileChunkRangePlan {
    /// The layout of a single encrypted chunk.
    public struct Chunk {
        /// The zero-based chunk index.
        public let index: Int
        /// The combined length of the ciphertext and authentication tag.
        public let encryptedLength: Int

        public init(index: Int, encryptedLength: Int) {
            self.index = index
            self.encryptedLength = encryptedLength
        }
    }

    /// The requested chunk range.
    public let chunkRange: ClosedRange<Int>
    /// The corresponding byte range in the encrypted file.
    public let encryptedRange: ClosedRange<Int>
    /// The layout of each requested chunk.
    public let chunks: [Chunk]
    /// The total number of encrypted bytes covered by this plan.
    public let encryptedLength: Int

    public init(
        header: FileCryptoHeader,
        chunkRange: ClosedRange<Int>
    ) throws {
        let totalChunks = Int(header.totalChunks)
        guard totalChunks > 0,
              chunkRange.lowerBound >= 0,
              chunkRange.lowerBound <= chunkRange.upperBound,
              chunkRange.upperBound < totalChunks
        else {
            throw FileCryptoError.invalidChunkRange
        }

        let firstRange = try Self.encryptedRange(
            header: header,
            chunkIndex: chunkRange.lowerBound
        )
        let lastRange = try Self.encryptedRange(
            header: header,
            chunkIndex: chunkRange.upperBound
        )
        let chunks = try chunkRange.map { chunkIndex in
            Chunk(
                index: chunkIndex,
                encryptedLength: try Self.encryptedChunkLength(
                    header: header,
                    chunkIndex: chunkIndex
                )
            )
        }

        self.chunkRange = chunkRange
        self.encryptedRange = firstRange.lowerBound...lastRange.upperBound
        self.chunks = chunks
        self.encryptedLength =
            encryptedRange.upperBound - encryptedRange.lowerBound + 1
    }

    /// Returns the byte range a single chunk occupies in the encrypted file.
    public static func encryptedRange(
        header: FileCryptoHeader,
        chunkIndex: Int
    ) throws -> ClosedRange<Int> {
        let chunkSize = Int(header.chunkSize)
        let encryptedChunkSize = try encryptedChunkLength(
            header: header,
            chunkIndex: chunkIndex
        )
        let offset = FileCryptoHeader.size
            + chunkIndex
            * (chunkSize + FileCryptoConstants.gcmTagSize)
        return offset...(offset + encryptedChunkSize - 1)
    }

    /// Returns the combined ciphertext and authentication tag length of a single chunk.
    public static func encryptedChunkLength(
        header: FileCryptoHeader,
        chunkIndex: Int
    ) throws -> Int {
        // The header is not authenticated (SEC-170): confirm the fields agree
        // and cannot overflow before doing any Int arithmetic.
        do {
            _ = try header.validatedEncryptedFileSize()
        } catch {
            throw FileCryptoError.invalidChunkRange
        }
        let totalChunks = Int(header.totalChunks)
        guard totalChunks > 0,
              chunkIndex >= 0,
              chunkIndex < totalChunks
        else {
            throw FileCryptoError.invalidChunkRange
        }

        return header.plaintextSize(ofChunk: chunkIndex)
            + FileCryptoConstants.gcmTagSize
    }
}

/// Splits an encrypted byte stream into complete encrypted file chunks.
public final class EncryptedFileChunkParser {
    private let plan: EncryptedFileChunkRangePlan
    private var buffer = Data()
    private var nextChunkOffset = 0

    public init(plan: EncryptedFileChunkRangePlan) {
        self.plan = plan
    }

    /// Appends bytes and returns all chunks completed by the new data.
    public func append(_ data: Data) throws -> [EncryptedFileChunk] {
        guard !data.isEmpty else {
            return []
        }

        buffer.append(data)
        var chunks: [EncryptedFileChunk] = []

        while nextChunkOffset < plan.chunks.count {
            let chunk = plan.chunks[nextChunkOffset]
            guard buffer.count >= chunk.encryptedLength else {
                break
            }

            let encryptedChunk = Data(buffer.prefix(chunk.encryptedLength))
            buffer.removeFirst(chunk.encryptedLength)
            nextChunkOffset += 1
            chunks.append(
                EncryptedFileChunk(
                    chunkIndex: chunk.index,
                    data: encryptedChunk
                )
            )
        }

        return chunks
    }

    /// Verifies that the stream ended on a complete chunk boundary.
    public func finish() throws {
        guard buffer.isEmpty,
              nextChunkOffset == plan.chunks.count
        else {
            throw FileCryptoError.incompleteEncryptedChunkData
        }
    }
}
