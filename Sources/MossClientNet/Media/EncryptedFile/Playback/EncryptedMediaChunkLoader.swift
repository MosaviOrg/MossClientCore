//
//  EncryptedMediaChunkLoader.swift
//  MossClientNet
//

import Foundation
import MossClientCore

/// Chains merged Range downloads, chunk decryption, and in-memory caching.
final class EncryptedMediaChunkLoader {
    private let source: EncryptedMessageSource
    private let transportPolicy: EncryptedMediaTransportPolicy
    private let encryptedMediaChunkSize: UInt64
    private let downloadService = EncryptedRemoteDownloadService.shared
    private let decryptor = FileChunkDecryptor()
    private let cache: EncryptedMediaChunkCache
    private let isClosed: () -> Bool

    init(
        source: EncryptedMessageSource,
        transportPolicy: EncryptedMediaTransportPolicy,
        encryptedMediaChunkSize: UInt64,
        cache: EncryptedMediaChunkCache,
        isClosed: @escaping () -> Bool
    ) {
        self.source = source
        self.transportPolicy = transportPolicy
        self.encryptedMediaChunkSize = encryptedMediaChunkSize
        self.cache = cache
        self.isClosed = isClosed
    }

    func loadHeaderAndInitialChunk() async throws -> FileCryptoHeader {
        try Task.checkCancellation()
        guard isClosed() == false else {
            throw CancellationError()
        }
        let result = try await downloadService.fetchHeaderAndInitialEncryptedChunk(
            source: source,
            transportPolicy: transportPolicy,
            expectedChunkSize: Int(encryptedMediaChunkSize)
        )

        if let initialChunk = result.initialChunk {
            let decrypted = try decryptor.decryptChunk(
                encryptedData: initialChunk.data,
                fileKey: source.fileKey,
                baseNonce: result.header.baseNonce,
                chunkIndex: UInt32(initialChunk.chunkIndex)
            ).plaintext
            cache.storeChunk(decrypted, at: initialChunk.chunkIndex)
        }

        return result.header
    }

    func streamDecryptedChunks(
        from firstChunkIndex: Int,
        through lastChunkIndex: Int,
        header: FileCryptoHeader,
        onDecryptedChunk: @escaping (Int, Data) async throws -> Void
    ) async throws {
        try Task.checkCancellation()
        guard isClosed() == false else {
            throw CancellationError()
        }
        guard firstChunkIndex <= lastChunkIndex else {
            return
        }

        var networkStartChunkIndex = firstChunkIndex
        while networkStartChunkIndex <= lastChunkIndex,
              let cached = cache.cachedChunk(at: networkStartChunkIndex) {
            try await onDecryptedChunk(networkStartChunkIndex, cached)
            networkStartChunkIndex += 1
            try Task.checkCancellation()
            guard isClosed() == false else {
                throw CancellationError()
            }
        }

        guard networkStartChunkIndex <= lastChunkIndex else {
            return
        }

        try await downloadService.streamEncryptedChunks(
            source: source,
            header: header,
            chunkRange: networkStartChunkIndex...lastChunkIndex,
            transportPolicy: transportPolicy
        ) { [self] encryptedChunk in
            try Task.checkCancellation()
            guard isClosed() == false else {
                throw CancellationError()
            }

            let decrypted = try decryptor.decryptChunk(
                encryptedData: encryptedChunk.data,
                fileKey: source.fileKey,
                baseNonce: header.baseNonce,
                chunkIndex: UInt32(encryptedChunk.chunkIndex)
            ).plaintext

            try Task.checkCancellation()
            guard isClosed() == false else {
                throw CancellationError()
            }

            cache.storeChunk(decrypted, at: encryptedChunk.chunkIndex)
            try await onDecryptedChunk(encryptedChunk.chunkIndex, decrypted)
        }
    }
}
