//
//  EncryptedRemoteDownloadService.swift
//  MossClientNet
//

import Foundation
import MossClientCore

public struct EncryptedMediaHeaderInitialChunk {
    public let header: FileCryptoHeader
    public let initialChunk: EncryptedFileChunk?
}

/// Downloads ciphertext and decrypts it locally as needed.
public final class EncryptedRemoteDownloadService {
    public static let shared = EncryptedRemoteDownloadService()

    struct EncryptedDownloadArtifact {
        let fileURL: URL
        let requiresCleanup: Bool
    }

    let decryptor = FileChunkDecryptor()

    private init() {}

    public func cachedImageURL(source: EncryptedMessageSource, thumbnail: Bool) -> URL? {
        guard let path = source.imagePath(thumbnail: thumbnail) else {
            return nil
        }
        return EncryptedMediaLocalCache.imageURL(filePath: path)
    }

    public func cachedFileURL(source: EncryptedMessageSource) -> URL {
        EncryptedMediaLocalCache.fileURL(filePath: source.plaintext)
    }

    /// Downloads an image thumbnail or video cover.
    public func downloadThumbnailImage(source: EncryptedMessageSource) async throws -> URL {
        guard let path = source.imagePath(thumbnail: true) else {
            throw EncryptedMessageError.invalidPath
        }
        let destinationURL = EncryptedMediaLocalCache.imageURL(filePath: path)
        return try await downloadDecryptedFile(
            path: path,
            fileKey: source.fileKey,
            expectedFileHash: source.expectedFileHash(forPath: path),
            destinationURL: destinationURL,
            transportPolicy: .directURLSession
        )
    }

    /// Downloads the original image.
    public func downloadOriginalImage(source: EncryptedMessageSource) async throws -> URL {
        let destinationURL = EncryptedMediaLocalCache.imageURL(filePath: source.plaintext)
        return try await downloadDecryptedFile(
            path: source.plaintext,
            fileKey: source.fileKey,
            expectedFileHash: source.fileHash,
            destinationURL: destinationURL,
            transportPolicy: .directURLSession
        )
    }

    public func downloadFile(source: EncryptedMessageSource) async throws -> URL {
        try await downloadDecryptedFile(
            path: source.plaintext,
            fileKey: source.fileKey,
            expectedFileHash: source.fileHash,
            destinationURL: cachedFileURL(source: source),
            transportPolicy: .directURLSession
        )
    }

    /// Encrypted video download and playback share KTV's ciphertext cache to avoid fetching the same ciphertext repeatedly.
    public func downloadVideo(
        source: EncryptedMessageSource,
        progressBlock: KTVCacheService.PrepareProgressBlock? = nil
    ) async throws -> URL {
        try await downloadDecryptedFile(
            path: source.plaintext,
            fileKey: source.fileKey,
            expectedFileHash: source.fileHash,
            destinationURL: cachedFileURL(source: source),
            transportPolicy: .ktvCipherCache,
            progressBlock: progressBlock
        )
    }

    public func fetchHeader(
        source: EncryptedMessageSource,
        transportPolicy: EncryptedMediaTransportPolicy = .directURLSession
    ) async throws -> FileCryptoHeader {
        let data = try await fetchEncryptedData(
            path: source.plaintext,
            range: 0...(FileCryptoHeader.size - 1),
            transportPolicy: transportPolicy
        )
        let headerData = data.prefix(FileCryptoHeader.size)
        guard headerData.count == FileCryptoHeader.size else {
            throw EncryptedMessageError.headerUnavailable
        }
        return try FileChunkDecryptor().parseHeader(data: Data(headerData))
    }

    public func fetchHeaderAndInitialEncryptedChunk(
        source: EncryptedMessageSource,
        transportPolicy: EncryptedMediaTransportPolicy = .directURLSession,
        expectedChunkSize: Int
    ) async throws -> EncryptedMediaHeaderInitialChunk {
        let expectedEncryptedChunkSize = max(expectedChunkSize, 0) + FileChunkDecryptor.gcmTagSize
        let range = 0...(FileCryptoHeader.size + expectedEncryptedChunkSize - 1)
        let data = try await fetchEncryptedData(
            path: source.plaintext,
            range: range,
            transportPolicy: transportPolicy
        )
        let headerData = data.prefix(FileCryptoHeader.size)
        guard headerData.count == FileCryptoHeader.size else {
            throw EncryptedMessageError.headerUnavailable
        }

        let header = try FileChunkDecryptor().parseHeader(data: Data(headerData))
        let firstChunkLength: Int
        do {
            firstChunkLength = try EncryptedFileChunkRangePlan.encryptedChunkLength(
                header: header,
                chunkIndex: 0
            )
        } catch FileCryptoError.invalidChunkRange {
            throw EncryptedMessageError.unsupportedRequest
        }
        let encryptedBody = data.dropFirst(FileCryptoHeader.size)
        let initialChunk: EncryptedFileChunk?
        if encryptedBody.count >= firstChunkLength {
            initialChunk = EncryptedFileChunk(
                chunkIndex: 0,
                data: Data(encryptedBody.prefix(firstChunkLength))
            )
        } else {
            initialChunk = nil
        }

        return EncryptedMediaHeaderInitialChunk(header: header, initialChunk: initialChunk)
    }

    public func streamEncryptedChunks(
        source: EncryptedMessageSource,
        header: FileCryptoHeader,
        chunkRange: ClosedRange<Int>,
        transportPolicy: EncryptedMediaTransportPolicy = .directURLSession,
        onEncryptedChunk: @escaping (EncryptedFileChunk) async throws -> Void
    ) async throws {
        let plan: EncryptedFileChunkRangePlan
        do {
            plan = try EncryptedFileChunkRangePlan(header: header, chunkRange: chunkRange)
        } catch FileCryptoError.invalidChunkRange {
            throw EncryptedMessageError.unsupportedRequest
        }
        try await streamEncryptedData(
            path: source.plaintext,
            plan: plan,
            transportPolicy: transportPolicy,
            onEncryptedChunk: onEncryptedChunk
        )
    }
}
