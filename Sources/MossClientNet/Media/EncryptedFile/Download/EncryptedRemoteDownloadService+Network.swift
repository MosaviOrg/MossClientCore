//
//  EncryptedRemoteDownloadService+Network.swift
//  MossClientNet
//

import Foundation
import MossClientCore

extension EncryptedRemoteDownloadService {
    func fetchEncryptedData(
        path: String,
        range: ClosedRange<Int>,
        transportPolicy: EncryptedMediaTransportPolicy
    ) async throws -> Data {
        guard let url = EncryptedMediaPathBuilder.downloadURL(from: path) else {
            throw EncryptedMessageError.invalidPath
        }
        let request: URLRequest
        switch transportPolicy {
        case .directURLSession:
            request = try EncryptedMediaRequestSigner.signedRequest(url: url, range: range)
        case .ktvCipherCache:
            let proxyURL = ktvCacheService.proxyURL(url: url)
            let headers = try EncryptedMediaRequestSigner.signedHeaders(url: url, range: range)
            request = buildProxyRequest(url: proxyURL, headers: headers)
        }
        let (data, response) = try await URLSession.shared.data(for: request)
        try validateRangeResponse(response, dataLength: data.count, expectedRange: range)
        return data
    }

    func streamEncryptedData(
        path: String,
        plan: EncryptedFileChunkRangePlan,
        transportPolicy: EncryptedMediaTransportPolicy,
        onEncryptedChunk: @escaping (EncryptedFileChunk) async throws -> Void
    ) async throws {
        guard let url = EncryptedMediaPathBuilder.downloadURL(from: path) else {
            throw EncryptedMessageError.invalidPath
        }

        let request: URLRequest
        switch transportPolicy {
        case .directURLSession:
            request = try EncryptedMediaRequestSigner.signedRequest(url: url, range: plan.encryptedRange)
        case .ktvCipherCache:
            let proxyURL = ktvCacheService.proxyURL(url: url)
            let headers = try EncryptedMediaRequestSigner.signedHeaders(url: url, range: plan.encryptedRange)
            request = buildProxyRequest(url: proxyURL, headers: headers)
        }
        try await performChunkStreamRequest(request, plan: plan, onEncryptedChunk: onEncryptedChunk)
    }

    private func performChunkStreamRequest(
        _ request: URLRequest,
        plan: EncryptedFileChunkRangePlan,
        onEncryptedChunk: @escaping (EncryptedFileChunk) async throws -> Void
    ) async throws {
        let taskHolder = EncryptedMediaNetworkTaskHolder()
        var streamContinuation: AsyncThrowingStream<EncryptedFileChunk, Error>.Continuation?
        let stream = AsyncThrowingStream<EncryptedFileChunk, Error> { continuation in
            continuation.onTermination = { @Sendable _ in
                taskHolder.cancel()
            }
            streamContinuation = continuation
        }
        guard let continuation = streamContinuation else {
            throw EncryptedMessageError.invalidRangeResponse
        }

        let delegate = EncryptedMediaChunkTaskDelegate(plan: plan, continuation: continuation)
        let session = URLSession(configuration: .default, delegate: delegate, delegateQueue: nil)
        let task = session.dataTask(with: request)
        taskHolder.set(task: task, session: session)

        try await withTaskCancellationHandler {
            do {
                task.resume()
                for try await chunk in stream {
                    try Task.checkCancellation()
                    try await onEncryptedChunk(chunk)
                }
            } catch {
                taskHolder.cancel()
                throw error
            }
        } onCancel: {
            taskHolder.cancel()
        }
    }

    func downloadEncryptedFile(
        path: String,
        transportPolicy: EncryptedMediaTransportPolicy,
        progressBlock: KTVCacheService.PrepareProgressBlock? = nil
    ) async throws -> EncryptedDownloadArtifact {
        guard let url = EncryptedMediaPathBuilder.downloadURL(from: path) else {
            throw EncryptedMessageError.invalidPath
        }

        switch transportPolicy {
        case .directURLSession:
            let request = try EncryptedMediaRequestSigner.signedRequest(url: url)
            let (downloadedURL, response) = try await URLSession.shared.download(for: request)
            try validateFullResponse(response)
            let encryptedLocalURL = try temporaryEncryptedFileURL(path: path)
            try? FileManager.default.removeItem(at: encryptedLocalURL)
            try FileManager.default.moveItem(at: downloadedURL, to: encryptedLocalURL)
            return EncryptedDownloadArtifact(fileURL: encryptedLocalURL, requiresCleanup: true)
        case .ktvCipherCache:
            let headers = try EncryptedMediaRequestSigner.signedHeaders(url: url)
            let encryptedLocalURL = try await ktvCacheService.prepareData(
                url: url,
                headers: headers,
                progressBlock: progressBlock
            )
            return EncryptedDownloadArtifact(fileURL: encryptedLocalURL, requiresCleanup: false)
        }
    }

    private func buildProxyRequest(url: URL, headers: [String: String]) -> URLRequest {
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        headers.forEach { request.setValue($1, forHTTPHeaderField: $0) }
        return request
    }

    private func temporaryEncryptedFileURL(path: String) throws -> URL {
        let pathExtension = URL(
            fileURLWithPath: EncryptedMediaPathBuilder.fileName(from: path)
        ).pathExtension
        let fileName = pathExtension.isEmpty
            ? UUID().uuidString
            : UUID().uuidString + "." + pathExtension
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("moss-encrypted-downloads", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory.appendingPathComponent(fileName, isDirectory: false)
    }
}
