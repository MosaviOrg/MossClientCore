//
//  EncryptedMediaResourceLoader.swift
//  MossClientNet
//

import AVFoundation
import Foundation
import MossClientCore

/// Provides plaintext data to AVPlayer using remote Range requests and chunked decryption.
final class EncryptedMediaResourceLoader: NSObject, AVAssetResourceLoaderDelegate {
    let callbackQueue = DispatchQueue(label: "moss.encrypted.media.loader", qos: .userInitiated)

    private let maxCachedPlaintextBytes = 16 * 1024 * 1024
    private let source: EncryptedMessageSource
    private let transportPolicy: EncryptedMediaTransportPolicy
    private let encryptedMediaChunkSize: UInt64
    private let downloadService = EncryptedRemoteDownloadService.shared
    private let taskLock = NSLock()
    private var loadingTasks: [ObjectIdentifier: Task<Void, Never>] = [:]
    private var headerTask: Task<FileCryptoHeader, Error>?
    private var isClosed = false

    private lazy var chunkCache = EncryptedMediaChunkCache(
        maxPlaintextBytes: maxCachedPlaintextBytes
    )
    private lazy var chunkLoader = EncryptedMediaChunkLoader(
        source: source,
        transportPolicy: transportPolicy,
        encryptedMediaChunkSize: encryptedMediaChunkSize,
        cache: chunkCache,
        isClosed: { [weak self] in
            self?.isClosedLoader ?? true
        }
    )

    init(
        source: EncryptedMessageSource,
        transportPolicy: EncryptedMediaTransportPolicy,
        encryptedMediaChunkSize: UInt64
    ) {
        self.source = source
        self.transportPolicy = transportPolicy
        self.encryptedMediaChunkSize = encryptedMediaChunkSize
        super.init()
    }

    func resourceLoader(
        _ resourceLoader: AVAssetResourceLoader,
        shouldWaitForLoadingOfRequestedResource loadingRequest: AVAssetResourceLoadingRequest
    ) -> Bool {
        guard isClosedLoader == false else {
            loadingRequest.finishLoading(
                with: NSError(domain: NSURLErrorDomain, code: NSURLErrorCancelled)
            )
            return false
        }

        let identifier = ObjectIdentifier(loadingRequest)
        let task = Task { [weak self, loadingRequest] in
            guard let self else {
                loadingRequest.finishLoading(
                    with: NSError(domain: NSURLErrorDomain, code: NSURLErrorCancelled)
                )
                return
            }
            do {
                try await handleLoadingRequest(loadingRequest)
                loadingRequest.finishLoading()
            } catch {
                loadingRequest.finishLoading(with: error)
            }
            _ = self.taskLock.encryptedMediaSync {
                self.loadingTasks.removeValue(forKey: identifier)
            }
        }

        taskLock.encryptedMediaSync {
            loadingTasks[identifier] = task
        }
        return true
    }

    func resourceLoader(
        _ resourceLoader: AVAssetResourceLoader,
        didCancel loadingRequest: AVAssetResourceLoadingRequest
    ) {
        let identifier = ObjectIdentifier(loadingRequest)
        let task = taskLock.encryptedMediaSync {
            loadingTasks.removeValue(forKey: identifier)
        }
        task?.cancel()
    }

    func cancelAndClearCache() {
        let (loadingTasks, headerTask) = taskLock.encryptedMediaSync {
            isClosed = true
            let tasks = Array(self.loadingTasks.values)
            self.loadingTasks.removeAll()
            let headerTask = self.headerTask
            self.headerTask = nil
            return (tasks, headerTask)
        }
        loadingTasks.forEach { $0.cancel() }
        headerTask?.cancel()
        chunkCache.removeAll()
    }

    private func handleLoadingRequest(
        _ loadingRequest: AVAssetResourceLoadingRequest
    ) async throws {
        let header = try await loadHeader()

        if let contentRequest = loadingRequest.contentInformationRequest {
            contentRequest.contentLength = Int64(header.originalSize)
            contentRequest.isByteRangeAccessSupported = true
            contentRequest.contentType = EncryptedMediaPathBuilder.mimeType(from: source.plaintext)
        }

        guard let dataRequest = loadingRequest.dataRequest else {
            return
        }
        try await streamData(for: dataRequest, header: header)
    }

    private func loadHeader() async throws -> FileCryptoHeader {
        try Task.checkCancellation()
        guard isClosedLoader == false else {
            throw CancellationError()
        }

        let task = try taskLock.encryptedMediaSync { () throws -> Task<FileCryptoHeader, Error> in
            guard isClosed == false else {
                throw CancellationError()
            }
            if let headerTask {
                return headerTask
            }
            let task = Task { [self] in
                do {
                    return try await chunkLoader.loadHeaderAndInitialChunk()
                } catch {
                    return try await downloadService.fetchHeader(
                        source: source,
                        transportPolicy: transportPolicy
                    )
                }
            }
            headerTask = task
            return task
        }
        return try await task.value
    }

    private func streamData(
        for request: AVAssetResourceLoadingDataRequest,
        header: FileCryptoHeader
    ) async throws {
        var context = EncryptedMediaLoadingRequestContext(request: request, header: header)
        let chunkSize = Int(header.chunkSize)
        guard chunkSize > 0 else {
            throw EncryptedMessageError.unsupportedRequest
        }
        let startChunkIndex = context.startOffset / chunkSize
        guard context.isComplete == false else {
            return
        }

        let endOffset = context.startOffset + context.requestedLength - 1
        let lastChunkIndex = min(endOffset / chunkSize, Int(header.totalChunks) - 1)
        guard lastChunkIndex >= startChunkIndex else {
            throw EncryptedMessageError.unsupportedRequest
        }

        try await chunkLoader.streamDecryptedChunks(
            from: startChunkIndex,
            through: lastChunkIndex,
            header: header
        ) { chunkIndex, chunkData in
            try Task.checkCancellation()
            guard context.isComplete == false else {
                return
            }
            let responseSlice = context.responseSlice(
                from: chunkData,
                chunkIndex: chunkIndex,
                chunkSize: chunkSize
            )
            guard responseSlice.isEmpty == false else {
                return
            }
            request.respond(with: responseSlice)
            context.advance(by: responseSlice.count)
        }
    }

    private var isClosedLoader: Bool {
        taskLock.encryptedMediaSync { isClosed }
    }
}
