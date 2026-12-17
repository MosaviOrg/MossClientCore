//
//  FileChunkDecryptor.swift
//  MossClientCore
//

import CryptoKit
import Foundation
import MossKitExtension

/// Decrypted chunk information.
public struct DecryptedChunkInfo {
    /// The plaintext data.
    public let plaintext: Data
    /// The zero-based chunk index.
    public let chunkIndex: UInt32

    public init(plaintext: Data, chunkIndex: UInt32) {
        self.plaintext = plaintext
        self.chunkIndex = chunkIndex
    }
}

/// The result of decrypting a file.
public struct FileDecryptionResult {
    /// The decrypted output file URL.
    public let decryptedFileURL: URL
    /// The size of the original file in bytes.
    public let originalSize: UInt64
    /// The file hash computed when hash verification is requested.
    public let originalFileHash: String?

    public init(
        decryptedFileURL: URL,
        originalSize: UInt64,
        originalFileHash: String?
    ) {
        self.decryptedFileURL = decryptedFileURL
        self.originalSize = originalSize
        self.originalFileHash = originalFileHash
    }
}

/// Decrypts files in authenticated chunks.
public final class FileChunkDecryptor {
    /// The size of the GCM tag in bytes.
    public static let gcmTagSize = FileCryptoConstants.gcmTagSize

    public init() {}

    // MARK: - Header Parsing

    /// Parses the header from an encrypted file.
    /// - Parameter fileURL: The encrypted file URL.
    /// - Returns: The parsed header.
    public func parseHeader(fileURL: URL) throws -> FileCryptoHeader {
        guard FileManager.default.fileExists(atPath: fileURL.path) else {
            throw FileCryptoError.fileNotFound(fileURL)
        }

        let handle = try FileHandle(forReadingFrom: fileURL)
        defer { try? handle.close() }

        guard let headerData = try handle.read(
            upToCount: FileCryptoHeader.size
        ), headerData.count == FileCryptoHeader.size else {
            throw FileCryptoError.invalidHeader
        }
        return try FileCryptoHeader(data: headerData)
    }

    /// Parses the header from data.
    /// - Parameter data: Data containing at least 32 bytes.
    /// - Returns: The parsed header.
    public func parseHeader(data: Data) throws -> FileCryptoHeader {
        try FileCryptoHeader(data: data)
    }

    // MARK: - File Decryption

    /// Decrypts an entire file using streaming I/O.
    ///
    /// The v1 header is not authenticated, so the header fields are checked
    /// against each other and the real ciphertext length must match the
    /// header exactly (SEC-170). Each chunk is read at the exact length the
    /// header implies. On failure the partial output file is removed.
    ///
    /// Note: with the v1 format, a party that can rewrite the stored
    /// ciphertext can still drop whole trailing chunks and rewrite the header
    /// to match. Only `expectedFileHash` detects that.
    /// - Parameters:
    ///   - sourceURL: The encrypted file URL.
    ///   - destinationURL: The decrypted output file URL.
    ///   - fileKey: The 32-byte file key.
    ///   - verifyHash: Whether to compute and return the plaintext file hash.
    ///   - expectedFileHash: The expected plaintext SHA-256 as 64 hex
    ///     characters. When provided, the plaintext hash is computed and
    ///     compared, and a mismatch throws `FileCryptoError.fileHashMismatch`.
    ///   - progressHandler: A callback that receives the number of completed chunks and the total number of chunks.
    /// - Returns: The file decryption result.
    public func decryptFile(
        sourceURL: URL,
        destinationURL: URL,
        fileKey: Data,
        verifyHash: Bool = false,
        expectedFileHash: String? = nil,
        progressHandler: ((Int, Int) -> Void)? = nil
    ) throws -> FileDecryptionResult {
        guard fileKey.count == FileCryptoConstants.fileKeySize else {
            throw FileCryptoError.decryptionFailed(
                "fileKey must be 32 bytes"
            )
        }
        let expectedHashBytes = try expectedFileHash.map {
            try FileCryptoDerivation.validatedFileHashBytes($0)
        }

        // Verify that the file exists.
        guard FileManager.default.fileExists(atPath: sourceURL.path) else {
            throw FileCryptoError.fileNotFound(sourceURL)
        }

        // Parse and validate the header, then compare with the real size.
        let header = try parseHeader(fileURL: sourceURL)
        let expectedEncryptedSize = try header.validatedEncryptedFileSize()
        let attributes = try FileManager.default.attributesOfItem(
            atPath: sourceURL.path
        )
        guard let actualEncryptedSize =
            (attributes[.size] as? NSNumber)?.uint64Value
        else {
            throw FileCryptoError.fileReadFailed("Cannot get file size")
        }
        guard actualEncryptedSize == expectedEncryptedSize else {
            throw FileCryptoError.encryptedSizeMismatch(
                expected: expectedEncryptedSize,
                actual: actualEncryptedSize
            )
        }

        // Open the input file.
        let inputHandle = try FileHandle(forReadingFrom: sourceURL)
        defer { try? inputHandle.close() }

        // Skip the header.
        try inputHandle.seek(toOffset: UInt64(FileCryptoHeader.size))

        // Create the output file.
        FileManager.default.createFile(
            atPath: destinationURL.path,
            contents: nil
        )
        let outputHandle = try FileHandle(forWritingTo: destinationURL)
        var succeeded = false
        defer {
            try? outputHandle.close()
            if !succeeded {
                try? FileManager.default.removeItem(at: destinationURL)
            }
        }

        // Create the symmetric key.
        let symmetricKey = SymmetricKey(data: fileKey)

        // Compute the plaintext hash when requested.
        let shouldHash = verifyHash || expectedHashBytes != nil
        var hasher: SHA256? = shouldHash ? SHA256() : nil

        // Decrypt chunks one by one.
        let totalChunks = Int(header.totalChunks)

        for chunkIndex in 0..<totalChunks {
            try autoreleasepool {
                // Read the encrypted chunk (ciphertext followed by the tag)
                // at the exact length the header implies.
                let encryptedChunkSize =
                    header.plaintextSize(ofChunk: chunkIndex)
                    + Self.gcmTagSize
                guard let encryptedChunk = try inputHandle.read(
                    upToCount: encryptedChunkSize
                ), encryptedChunk.count == encryptedChunkSize else {
                    throw FileCryptoError.incompleteEncryptedChunkData
                }

                // Split the ciphertext and authentication tag.
                let ciphertextSize =
                    encryptedChunk.count - Self.gcmTagSize
                let ciphertext = encryptedChunk.prefix(ciphertextSize)
                let tag = encryptedChunk.suffix(Self.gcmTagSize)

                // Derive the chunk nonce.
                let nonce = try FileCryptoDerivation.deriveChunkNonce(
                    baseNonce: header.baseNonce,
                    chunkIndex: UInt32(chunkIndex)
                )

                // Decrypt with AES-GCM.
                let plaintext: Data
                do {
                    let sealedBox = try AES.GCM.SealedBox(
                        nonce: nonce,
                        ciphertext: ciphertext,
                        tag: tag
                    )
                    plaintext = try AES.GCM.open(
                        sealedBox,
                        using: symmetricKey
                    )
                } catch {
                    throw FileCryptoError.authenticationFailed
                }

                // Write the plaintext and update the hash.
                try outputHandle.write(contentsOf: plaintext)
                hasher?.update(data: plaintext)

                // Report progress.
                progressHandler?(chunkIndex, totalChunks)
            }
        }

        // Finish the plaintext hash.
        let fileHash: String?
        if let hasher {
            let digest = Data(hasher.finalize())
            if let expectedHashBytes, digest != expectedHashBytes {
                throw FileCryptoError.fileHashMismatch
            }
            fileHash = digest.hexString
        } else {
            fileHash = nil
        }

        succeeded = true
        return FileDecryptionResult(
            decryptedFileURL: destinationURL,
            originalSize: header.originalSize,
            originalFileHash: fileHash
        )
    }

    /// Decrypts complete encrypted data held in memory.
    ///
    /// Supports flows that decode and cache data after download. As with
    /// `decryptFile`, the header is validated and the data length must match
    /// the header exactly (SEC-170).
    /// - Parameters:
    ///   - encryptedData: Data consisting of the header followed by all encrypted chunks.
    ///   - fileKey: The 32-byte file key.
    ///   - expectedFileHash: The expected plaintext SHA-256 as 64 hex characters, if known.
    /// - Returns: The complete plaintext data.
    public func decryptData(
        _ encryptedData: Data,
        fileKey: Data,
        expectedFileHash: String? = nil
    ) throws -> Data {
        guard fileKey.count == FileCryptoConstants.fileKeySize else {
            throw FileCryptoError.decryptionFailed(
                "fileKey must be 32 bytes"
            )
        }
        let expectedHashBytes = try expectedFileHash.map {
            try FileCryptoDerivation.validatedFileHashBytes($0)
        }
        guard encryptedData.count >= FileCryptoHeader.size else {
            throw FileCryptoError.invalidHeader
        }

        let header = try parseHeader(
            data: Data(encryptedData.prefix(FileCryptoHeader.size))
        )
        let expectedEncryptedSize = try header.validatedEncryptedFileSize()
        guard UInt64(encryptedData.count) == expectedEncryptedSize else {
            throw FileCryptoError.encryptedSizeMismatch(
                expected: expectedEncryptedSize,
                actual: UInt64(encryptedData.count)
            )
        }

        // The length now matches the real data, so originalSize cannot exceed
        // encryptedData.count.
        let totalChunks = Int(header.totalChunks)
        let base = encryptedData.startIndex
        var cursor = FileCryptoHeader.size
        var plaintext = Data()
        plaintext.reserveCapacity(Int(header.originalSize))

        // Authenticate and decrypt each chunk with the header metadata,
        // keeping verification semantics consistent with file decryption.
        for chunkIndex in 0..<totalChunks {
            let encryptedChunkSize =
                header.plaintextSize(ofChunk: chunkIndex) + Self.gcmTagSize
            let nextCursor = cursor + encryptedChunkSize
            let chunk = try decryptChunk(
                encryptedData: encryptedData.subdata(
                    in: (base + cursor)..<(base + nextCursor)
                ),
                fileKey: fileKey,
                baseNonce: header.baseNonce,
                chunkIndex: UInt32(chunkIndex)
            )
            plaintext.append(chunk.plaintext)
            cursor = nextCursor
        }

        if let expectedHashBytes,
           SecureHash.sha256(plaintext) != expectedHashBytes {
            throw FileCryptoError.fileHashMismatch
        }
        return plaintext
    }

    // MARK: - Chunk Decryption

    /// Decrypts a single chunk.
    /// - Parameters:
    ///   - ciphertext: The ciphertext data.
    ///   - tag: The 16-byte GCM tag.
    ///   - fileKey: The 32-byte file key.
    ///   - baseNonce: The 12-byte base nonce.
    ///   - chunkIndex: The zero-based chunk index.
    /// - Returns: The decrypted chunk information.
    public func decryptChunk(
        ciphertext: Data,
        tag: Data,
        fileKey: Data,
        baseNonce: Data,
        chunkIndex: UInt32
    ) throws -> DecryptedChunkInfo {
        guard fileKey.count == FileCryptoConstants.fileKeySize else {
            throw FileCryptoError.decryptionFailed(
                "fileKey must be 32 bytes"
            )
        }
        guard baseNonce.count == FileCryptoConstants.baseNonceSize else {
            throw FileCryptoError.decryptionFailed(
                "baseNonce must be 12 bytes"
            )
        }
        guard tag.count == Self.gcmTagSize else {
            throw FileCryptoError.decryptionFailed(
                "tag must be 16 bytes"
            )
        }

        do {
            // Create the symmetric key.
            let symmetricKey = SymmetricKey(data: fileKey)

            // Derive the chunk nonce.
            let nonce = try FileCryptoDerivation.deriveChunkNonce(
                baseNonce: baseNonce,
                chunkIndex: chunkIndex
            )

            // Decrypt with AES-GCM.
            let sealedBox = try AES.GCM.SealedBox(
                nonce: nonce,
                ciphertext: ciphertext,
                tag: tag
            )
            let plaintext = try AES.GCM.open(
                sealedBox,
                using: symmetricKey
            )
            return DecryptedChunkInfo(
                plaintext: plaintext,
                chunkIndex: chunkIndex
            )
        } catch {
            throw FileCryptoError.authenticationFailed
        }
    }

    /// Decrypts a chunk containing the combined ciphertext and authentication tag.
    /// - Parameters:
    ///   - encryptedData: The ciphertext followed by the 16-byte GCM tag.
    ///     A tag-only chunk with no ciphertext (Android's empty file) is valid.
    ///   - fileKey: The 32-byte file key.
    ///   - baseNonce: The 12-byte base nonce.
    ///   - chunkIndex: The zero-based chunk index.
    /// - Returns: The decrypted chunk information.
    public func decryptChunk(
        encryptedData: Data,
        fileKey: Data,
        baseNonce: Data,
        chunkIndex: UInt32
    ) throws -> DecryptedChunkInfo {
        guard encryptedData.count >= Self.gcmTagSize else {
            throw FileCryptoError.decryptionFailed(
                "encryptedData too short"
            )
        }

        let ciphertextSize =
            encryptedData.count - Self.gcmTagSize
        return try decryptChunk(
            ciphertext: Data(encryptedData.prefix(ciphertextSize)),
            tag: Data(encryptedData.suffix(Self.gcmTagSize)),
            fileKey: fileKey,
            baseNonce: baseNonce,
            chunkIndex: chunkIndex
        )
    }
}
