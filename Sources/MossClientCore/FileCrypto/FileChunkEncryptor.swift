//
//  FileChunkEncryptor.swift
//  MossClientCore
//

import CryptoKit
import Foundation
import MossKitExtension

/// Encrypted chunk information.
public struct EncryptedChunkInfo {
    /// The ciphertext data.
    public let ciphertext: Data
    /// The 16-byte GCM tag.
    public let tag: Data
    /// The zero-based chunk index.
    public let chunkIndex: UInt32

    /// The ciphertext followed by the GCM tag.
    public var combined: Data {
        ciphertext + tag
    }

    public init(ciphertext: Data, tag: Data, chunkIndex: UInt32) {
        self.ciphertext = ciphertext
        self.tag = tag
        self.chunkIndex = chunkIndex
    }
}

/// Encryption parameters generated in advance without encrypting the file contents.
public struct FileEncryptionPrepareResult {
    /// The file hash as 64 hexadecimal characters.
    public let originalFileHash: String
    /// The file ID as 64 hexadecimal characters.
    public let fileId: String
    /// The 32-byte encryption key.
    public let fileKey: Data
    /// The 12-byte base nonce.
    public let baseNonce: Data
    /// The size of the original file in bytes.
    public let originalSize: UInt64
    /// The total number of chunks.
    public let totalChunks: Int
    /// The chunk size in bytes.
    public let chunkSize: UInt64

    /// The encrypted file header built from the pre-generated parameters.
    public var header: FileCryptoHeader {
        FileCryptoHeader(
            chunkSize: UInt32(chunkSize),
            totalChunks: UInt32(totalChunks),
            originalSize: originalSize,
            baseNonce: baseNonce
        )
    }

    /// The size of the final encrypted file in bytes.
    public var encryptedFileSize: UInt64 {
        var encryptedSize = UInt64(FileCryptoHeader.size)

        for index in 0..<totalChunks {
            let offset = UInt64(index) * chunkSize
            let remainingSize = originalSize - offset
            let currentChunkSize = min(chunkSize, remainingSize)
            encryptedSize += currentChunkSize
                + UInt64(FileCryptoConstants.gcmTagSize)
        }

        return encryptedSize
    }

    public init(
        originalFileHash: String,
        fileId: String,
        fileKey: Data,
        baseNonce: Data,
        originalSize: UInt64,
        totalChunks: Int,
        chunkSize: UInt64
    ) {
        self.originalFileHash = originalFileHash
        self.fileId = fileId
        self.fileKey = fileKey
        self.baseNonce = baseNonce
        self.originalSize = originalSize
        self.totalChunks = totalChunks
        self.chunkSize = chunkSize
    }
}

/// The result of encrypting a file.
public struct FileEncryptionResult {
    /// The file ID as 64 hexadecimal characters.
    public let fileId: String
    /// The original file hash as 64 hexadecimal characters.
    public let originalFileHash: String
    /// The 32-byte encryption key used for message delivery.
    public let fileKey: Data
    /// The encrypted file header.
    public let header: FileCryptoHeader
    /// The encrypted output file URL.
    public let encryptedFileURL: URL
    /// The size of the encrypted file in bytes.
    public let encryptedFileSize: UInt64

    public init(
        fileId: String,
        originalFileHash: String,
        fileKey: Data,
        header: FileCryptoHeader,
        encryptedFileURL: URL,
        encryptedFileSize: UInt64
    ) {
        self.fileId = fileId
        self.originalFileHash = originalFileHash
        self.fileKey = fileKey
        self.header = header
        self.encryptedFileURL = encryptedFileURL
        self.encryptedFileSize = encryptedFileSize
    }
}

/// Encrypts files in authenticated chunks.
public final class FileChunkEncryptor {
    private let chunkSize: UInt64

    /// Creates a file encryptor.
    /// - Parameter chunkSize: The chunk size. Defaults to 5 MB.
    public init(
        chunkSize: UInt64 = FileCryptoDerivation.defaultChunkSize
    ) {
        self.chunkSize = chunkSize
    }

    // MARK: - Encryption Preparation

    /// Generates the hash, key, and nonce without encrypting the file contents.
    /// - Parameters:
    ///   - fileURL: The source file URL.
    ///   - saltBytes: The 32-byte caller-provided derivation salt.
    ///   - fileKeyOverride: An optional caller-provided file key.
    /// - Returns: The pre-generated encryption parameters.
    public func prepareEncryption(
        fileURL: URL,
        saltBytes: Data,
        fileKeyOverride: Data? = nil
    ) throws -> FileEncryptionPrepareResult {
        // Verify that the file exists.
        guard FileManager.default.fileExists(atPath: fileURL.path) else {
            throw FileCryptoError.fileNotFound(fileURL)
        }

        guard chunkSize > 0,
              chunkSize <= UInt64(UInt32.max) else {
            throw FileCryptoError.invalidChunkSize
        }

        if let fileKeyOverride,
           fileKeyOverride.count != FileCryptoConstants.fileKeySize {
            throw FileCryptoError.encryptionFailed(
                "fileKey must be 32 bytes"
            )
        }

        // Read the file size.
        let attributes = try FileManager.default.attributesOfItem(
            atPath: fileURL.path
        )
        guard let fileSize = attributes[.size] as? UInt64 else {
            throw FileCryptoError.fileReadFailed("Cannot get file size")
        }

        // Compute file_hash with streaming SHA-256.
        let fileHash = try SecureHash.sha256(fileAt: fileURL).hexString

        // Derive file_id.
        let fileId = try FileCryptoDerivation.deriveFileId(
            fileHash: fileHash,
            chunkSize: chunkSize,
            saltBytes: saltBytes
        )

        // Derive file_key and base_nonce.
        let derived = try FileCryptoDerivation.deriveFileKeyAndBaseNonce(
            fileHash: fileHash,
            chunkSize: chunkSize,
            saltBytes: saltBytes
        )

        // Compute the total number of chunks.
        return FileEncryptionPrepareResult(
            originalFileHash: fileHash,
            fileId: fileId,
            fileKey: fileKeyOverride ?? derived.fileKey,
            baseNonce: derived.baseNonce,
            originalSize: fileSize,
            totalChunks: Int(
                ceil(Double(fileSize) / Double(chunkSize))
            ),
            chunkSize: chunkSize
        )
    }

    // MARK: - File Encryption

    /// Encrypts an entire file using streaming I/O.
    /// - Parameters:
    ///   - sourceURL: The source file URL.
    ///   - destinationURL: The encrypted output file URL.
    ///   - saltBytes: The 32-byte caller-provided derivation salt.
    ///   - fileKeyOverride: An optional caller-provided file key.
    ///   - progressHandler: A callback that receives the number of completed chunks and the total number of chunks.
    /// - Returns: The file encryption result.
    public func encryptFile(
        sourceURL: URL,
        destinationURL: URL,
        saltBytes: Data,
        fileKeyOverride: Data? = nil,
        progressHandler: ((Int, Int) -> Void)? = nil
    ) throws -> FileEncryptionResult {
        // Generate the encryption parameters.
        let prepare = try prepareEncryption(
            fileURL: sourceURL,
            saltBytes: saltBytes,
            fileKeyOverride: fileKeyOverride
        )

        // Create the output file.
        FileManager.default.createFile(
            atPath: destinationURL.path,
            contents: nil
        )

        // Read plaintext chunks with ChunkedFileReader.
        let chunkedFile = ChunkedFileReader(chunkSize: chunkSize)
        try chunkedFile.openFile(fileURL: sourceURL)
        defer { chunkedFile.closeFile() }

        let outputHandle = try FileHandle(forWritingTo: destinationURL)
        defer { try? outputHandle.close() }

        // Build the encrypted file header.
        let header = prepare.header

        // Write the header.
        outputHandle.write(header.toData())

        // Create the symmetric key.
        let symmetricKey = SymmetricKey(data: prepare.fileKey)

        // Encrypt chunks one by one.
        while let chunkInfo = try chunkedFile.nextChunk() {
            try autoreleasepool {
                // Derive the chunk nonce.
                let nonce = try FileCryptoDerivation.deriveChunkNonce(
                    baseNonce: prepare.baseNonce,
                    chunkIndex: UInt32(chunkInfo.index)
                )

                // Encrypt with AES-GCM.
                let sealedBox = try AES.GCM.seal(
                    chunkInfo.data,
                    using: symmetricKey,
                    nonce: nonce
                )

                // Write the ciphertext followed by the authentication tag.
                outputHandle.write(sealedBox.ciphertext)
                outputHandle.write(sealedBox.tag)

                // Report progress.
                progressHandler?(chunkInfo.index, prepare.totalChunks)
            }
        }

        // Read the encrypted file size.
        let encryptedAttributes =
            try FileManager.default.attributesOfItem(
                atPath: destinationURL.path
            )
        let encryptedFileSize =
            encryptedAttributes[.size] as? UInt64 ?? 0

        return FileEncryptionResult(
            fileId: prepare.fileId,
            originalFileHash: prepare.originalFileHash,
            fileKey: prepare.fileKey,
            header: header,
            encryptedFileURL: destinationURL,
            encryptedFileSize: encryptedFileSize
        )
    }

    // MARK: - Chunk Encryption

    /// Encrypts a single chunk for streaming operations.
    /// - Parameters:
    ///   - plaintext: The plaintext data.
    ///   - fileKey: The 32-byte file key.
    ///   - baseNonce: The 12-byte base nonce.
    ///   - chunkIndex: The zero-based chunk index.
    /// - Returns: The encrypted chunk information.
    public func encryptChunk(
        plaintext: Data,
        fileKey: Data,
        baseNonce: Data,
        chunkIndex: UInt32
    ) throws -> EncryptedChunkInfo {
        guard fileKey.count == FileCryptoConstants.fileKeySize else {
            throw FileCryptoError.encryptionFailed(
                "fileKey must be 32 bytes"
            )
        }
        guard baseNonce.count == FileCryptoConstants.baseNonceSize else {
            throw FileCryptoError.encryptionFailed(
                "baseNonce must be 12 bytes"
            )
        }

        do {
            // Derive the chunk nonce.
            let nonce = try FileCryptoDerivation.deriveChunkNonce(
                baseNonce: baseNonce,
                chunkIndex: chunkIndex
            )

            // Create the symmetric key.
            let symmetricKey = SymmetricKey(data: fileKey)

            // Encrypt with AES-GCM.
            let sealedBox = try AES.GCM.seal(
                plaintext,
                using: symmetricKey,
                nonce: nonce
            )
            return EncryptedChunkInfo(
                ciphertext: sealedBox.ciphertext,
                tag: sealedBox.tag,
                chunkIndex: chunkIndex
            )
        } catch {
            throw FileCryptoError.encryptionFailed(
                error.localizedDescription
            )
        }
    }
}
