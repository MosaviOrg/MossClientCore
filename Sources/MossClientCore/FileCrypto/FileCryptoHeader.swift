//
//  FileCryptoHeader.swift
//  MossClientCore
//

import Foundation

/// The 32-byte encrypted file header.
///
/// Layout:
/// | Field | Bytes | Offset |
/// |-------|-------|--------|
/// | Version | 1 | 0 |
/// | Chunk size | 4 | 1 |
/// | Total chunks | 4 | 5 |
/// | Original size | 8 | 9 |
/// | Base nonce | 12 | 17 |
/// | Reserved | 3 | 29 |
public struct FileCryptoHeader {
    /// The total header size.
    public static let size: Int = 32
    /// The current format version.
    public static let currentVersion: UInt8 = 0x01

    // MARK: - Offsets

    private static let versionOffset = 0
    private static let chunkSizeOffset = 1
    private static let totalChunksOffset = 5
    private static let originalSizeOffset = 9
    private static let baseNonceOffset = 17

    // MARK: - Properties

    /// The format version.
    public let version: UInt8
    /// The plaintext chunk size in bytes.
    public let chunkSize: UInt32
    /// The total number of chunks.
    public let totalChunks: UInt32
    /// The size of the original file in bytes.
    public let originalSize: UInt64
    /// The 12-byte base nonce.
    public let baseNonce: Data

    // MARK: - Initialization

    /// Creates a file header.
    /// - Parameters:
    ///   - chunkSize: The chunk size in bytes.
    ///   - totalChunks: The total number of chunks.
    ///   - originalSize: The size of the original file in bytes.
    ///   - baseNonce: The 12-byte base nonce.
    public init(
        chunkSize: UInt32,
        totalChunks: UInt32,
        originalSize: UInt64,
        baseNonce: Data
    ) {
        precondition(
            baseNonce.count == FileCryptoConstants.baseNonceSize,
            "baseNonce must be 12 bytes"
        )

        self.version = Self.currentVersion
        self.chunkSize = chunkSize
        self.totalChunks = totalChunks
        self.originalSize = originalSize
        self.baseNonce = baseNonce
    }

    /// Parses the header from data.
    /// - Parameter data: Data containing at least 32 bytes.
    /// - Throws: `FileCryptoError.invalidHeader`.
    public init(data: Data) throws {
        guard data.count >= Self.size else {
            throw FileCryptoError.invalidHeader
        }

        // Version (1 byte, offset 0)
        version = data[Self.versionOffset]

        // Validate the format version.
        guard version == Self.currentVersion else {
            throw FileCryptoError.headerVersionMismatch(
                expected: Self.currentVersion,
                actual: version
            )
        }

        // Chunk size (4 bytes, offset 1, big-endian)
        chunkSize = data
            .subdata(in: Self.chunkSizeOffset..<Self.chunkSizeOffset + 4)
            .withUnsafeBytes { $0.load(as: UInt32.self).bigEndian }
        // Total chunks (4 bytes, offset 5, big-endian)
        totalChunks = data
            .subdata(in: Self.totalChunksOffset..<Self.totalChunksOffset + 4)
            .withUnsafeBytes { $0.load(as: UInt32.self).bigEndian }
        // Original size (8 bytes, offset 9, big-endian)
        originalSize = data
            .subdata(in: Self.originalSizeOffset..<Self.originalSizeOffset + 8)
            .withUnsafeBytes { $0.load(as: UInt64.self).bigEndian }
        // Base nonce (12 bytes, offset 17)
        let baseNonceEndOffset =
            Self.baseNonceOffset + FileCryptoConstants.baseNonceSize
        baseNonce = data.subdata(
            in: Self.baseNonceOffset..<baseNonceEndOffset
        )

        // Reserved (3 bytes, offset 29), ignored when parsing.
    }

    // MARK: - Layout Validation

    /// Checks that the header fields agree with each other and returns the
    /// total encrypted file size they imply.
    ///
    /// The v1 header is not authenticated (SEC-170), so before decrypting the
    /// caller must confirm:
    /// - `chunkSize > 0`;
    /// - `totalChunks == ceil(originalSize / chunkSize)` (an empty file may
    ///   have 0 or 1 chunks: iOS writes 0, Android writes one empty chunk);
    /// - `header + originalSize + totalChunks * tag` does not overflow and
    ///   fits in `Int`.
    ///
    /// Comparing the returned value with the real ciphertext length rejects
    /// truncated data, trailing data, and an oversized `originalSize` meant to
    /// exhaust memory.
    /// - Throws: `FileCryptoError.invalidHeader`.
    public func validatedEncryptedFileSize() throws -> UInt64 {
        guard chunkSize > 0 else {
            throw FileCryptoError.invalidHeader
        }

        let (quotient, remainder) = originalSize.quotientAndRemainder(
            dividingBy: UInt64(chunkSize)
        )
        let expectedChunks = quotient + (remainder == 0 ? 0 : 1)
        let actualChunks = UInt64(totalChunks)
        let chunksMatch = originalSize == 0
            ? actualChunks <= 1
            : actualChunks == expectedChunks
        guard chunksMatch else {
            throw FileCryptoError.invalidHeader
        }

        // totalChunks <= UInt32.max, so multiplying by 16 cannot overflow.
        let tagBytes = actualChunks * UInt64(FileCryptoConstants.gcmTagSize)
        let (withTags, overflow1) = originalSize.addingReportingOverflow(
            tagBytes
        )
        let (total, overflow2) = withTags.addingReportingOverflow(
            UInt64(Self.size)
        )
        guard !overflow1, !overflow2, total <= UInt64(Int.max) else {
            throw FileCryptoError.invalidHeader
        }
        return total
    }

    /// Returns the plaintext size of a chunk. Call only after
    /// `validatedEncryptedFileSize()` has succeeded.
    func plaintextSize(ofChunk chunkIndex: Int) -> Int {
        let chunkSize = Int(chunkSize)
        let remaining = Int(originalSize) - chunkIndex * chunkSize
        return min(chunkSize, max(remaining, 0))
    }

    // MARK: - Serialization

    /// Serializes the header into 32 bytes of data.
    public func toData() -> Data {
        var data = Data(capacity: Self.size)

        // Version (1 byte)
        data.append(version)

        // Chunk size (4 bytes, big-endian)
        var chunkSizeBE = chunkSize.bigEndian
        withUnsafeBytes(of: &chunkSizeBE) { data.append(contentsOf: $0) }

        // Total chunks (4 bytes, big-endian)
        var totalChunksBE = totalChunks.bigEndian
        withUnsafeBytes(of: &totalChunksBE) { data.append(contentsOf: $0) }

        // Original size (8 bytes, big-endian)
        var originalSizeBE = originalSize.bigEndian
        withUnsafeBytes(of: &originalSizeBE) { data.append(contentsOf: $0) }

        // Base nonce (12 bytes)
        data.append(baseNonce)

        // Reserved (3 bytes, padded with 0x00)
        data.append(contentsOf: [UInt8](repeating: 0x00, count: 3))

        assert(data.count == Self.size, "Header size mismatch")
        return data
    }
}

// MARK: - Equatable Conformance

extension FileCryptoHeader: Equatable {
    public static func == (
        lhs: FileCryptoHeader,
        rhs: FileCryptoHeader
    ) -> Bool {
        lhs.version == rhs.version
            && lhs.chunkSize == rhs.chunkSize
            && lhs.totalChunks == rhs.totalChunks
            && lhs.originalSize == rhs.originalSize
            && lhs.baseNonce == rhs.baseNonce
    }
}
