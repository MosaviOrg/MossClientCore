//
//  KTVCacheService.swift
//  MossClientNet
//

import Foundation
import MossClientCore
import KTVHTTPCache

/// KTV HTTP cache service shared by Moss clients.
public let ktvCacheService = KTVCacheService.shared

public enum KTVCacheServiceError: LocalizedError {
    case buildLoader
    case cacheFileUnavailable

    public var errorDescription: String? {
        switch self {
        case .buildLoader:
            return "Failed to build KTV data loader"
        case .cacheFileUnavailable:
            return "KTV cache file unavailable"
        }
    }
}

public final class KTVCacheService: NSObject {
    public typealias PrepareProgressBlock = (_ progress: Double, _ loadedLength: Int64, _ totalLength: Int64) -> Void
    public typealias PrepareCompletionBlock = (_ cacheURL: URL?, _ error: Error?) -> Void

    public static let shared = KTVCacheService()

    private struct PrepareContext {
        let loader: KTVHCDataLoader
        let progressBlock: PrepareProgressBlock?
        let completionBlock: PrepareCompletionBlock
    }

    private let allowedCustomHeaderKeys = [
        "Timestamp",
        "Pubkey",
        "Device-ID",
        "Sign"
    ]

    private var prepareContextMap: [URL: PrepareContext] = [:]
    private let lock = NSLock()
    private let completionQueue = DispatchQueue(
        label: "com.mossclientcore.ktv-cache-completion"
    )

    private override init() {
        super.init()
        setupHTTPCache()
    }

    private func setupHTTPCache() {
        let maxCacheLength: Int64 = 2000 * 1024 * 1024
        KTVHTTPCache.cacheSetMaxCacheLength(maxCacheLength)
        KTVHTTPCache.logSetConsoleLogEnable(false)
        do {
            try KTVHTTPCache.proxyStart()
        } catch {
            MSLogger.error("🛜🛜🛜 NetworkEnvironment: KTVHTTPCache proxyStart error: \(error)", category: .network)
        }
        let currentAllowedHeaderKeys = KTVHTTPCache.downloadWhitelistHeaderKeys() ?? []
        KTVHTTPCache.downloadSetWhitelistHeaderKeys(
            Array(Set(currentAllowedHeaderKeys + allowedCustomHeaderKeys))
        )
        KTVHTTPCache.encodeSetURLConverter { url in
            url
        }
        KTVHTTPCache.downloadSetUnacceptableContentTypeDisposer { _, _ in
            // Allow KTV to keep downloading unrecognized file types.
            true
        }
    }

    /// Returns the KTV proxy URL.
    public func proxyURL(url: URL) -> URL {
        KTVHTTPCache.proxyURL(withOriginalURL: url)
    }

    /// Returns the URL of the complete cache file managed by KTV.
    public func cacheURL(url: URL) -> URL? {
        KTVHTTPCache.cacheCompleteFileURL(with: url)
    }

    /// Returns whether the complete KTV cache file exists.
    public func cacheExists(url: URL) -> Bool {
        guard let cacheURL = KTVHTTPCache.cacheCompleteFileURL(with: url) else {
            return false
        }
        return FileManager.default.fileExists(atPath: cacheURL.path)
    }

    public func prepare(
        url: URL,
        headers: [String: String]? = nil,
        progressBlock: PrepareProgressBlock? = nil,
        completionBlock: @escaping PrepareCompletionBlock
    ) {
        let request = buildRequest(url: url, headers: headers)
        guard let loader = KTVHTTPCache.cacheLoader(with: request) else {
            let error = KTVCacheServiceError.buildLoader
            MSLogger.error("🛜🛜🛜 NetworkEnvironment: KTVCacheService prepare error: \(error.localizedDescription)", category: .network)
            completionBlock(nil, error)
            return
        }

        loader.delegate = self
        let context = PrepareContext(
            loader: loader,
            progressBlock: progressBlock,
            completionBlock: completionBlock
        )
        lock.lock()
        let previousContext = prepareContextMap.updateValue(context, forKey: url)
        lock.unlock()

        previousContext?.loader.close()
        loader.prepare()
    }

    /// Fully pre-downloads the resource and returns the URL of the local cache file managed by KTV.
    public func prepareData(
        url: URL,
        headers: [String: String],
        progressBlock: PrepareProgressBlock? = nil
    ) async throws -> URL {
        if let cacheURL = cacheURL(url: url) {
            let attributes = try? FileManager.default.attributesOfItem(atPath: cacheURL.path)
            let fileSize = (attributes?[.size] as? NSNumber)?.int64Value ?? 0
            progressBlock?(1.0, fileSize, fileSize)
            return cacheURL
        }

        let request = buildRequest(url: url, headers: headers)
        guard let task = KTVDataLoaderTask(request: request, progressBlock: progressBlock) else {
            throw KTVCacheServiceError.buildLoader
        }
        try await task.load()
        guard let cacheURL = cacheURL(url: url) else {
            throw KTVCacheServiceError.cacheFileUnavailable
        }
        return cacheURL
    }

    public func closePrepare(url: URL) {
        lock.lock()
        let context = prepareContextMap.removeValue(forKey: url)
        lock.unlock()

        context?.loader.close()
    }

    private func takePrepareContext(loader: KTVHCDataLoader) -> PrepareContext? {
        guard let url = loader.request.url else {
            return nil
        }
        lock.lock()
        defer { lock.unlock() }

        guard let context = prepareContextMap[url], context.loader === loader else {
            return nil
        }
        prepareContextMap.removeValue(forKey: url)
        return context
    }

    private func prepareContext(loader: KTVHCDataLoader) -> PrepareContext? {
        guard let url = loader.request.url else {
            return nil
        }
        lock.lock()
        let context = prepareContextMap[url]
        lock.unlock()

        guard context?.loader === loader else {
            return nil
        }
        return context
    }

    private func buildRequest(url: URL, headers: [String: String]?) -> KTVHCDataRequest {
        KTVHCDataRequest(url: url, headers: headers)
    }
}

extension KTVCacheService: KTVHCDataLoaderDelegate {
    public func ktv_loaderDidFinish(_ loader: KTVHCDataLoader!) {
        guard let url = loader.request.url else {
            loader.close()
            return
        }
        guard let context = takePrepareContext(loader: loader) else {
            return
        }

        completionQueue.asyncAfter(deadline: .now() + 1.0) { [weak self] in
            if let cacheURL = self?.cacheURL(url: url) {
                context.completionBlock(cacheURL, nil)
            } else {
                self?.completionQueue.asyncAfter(deadline: .now() + 1.0) { [weak self] in
                    if let cacheURL = self?.cacheURL(url: url) {
                        context.completionBlock(cacheURL, nil)
                    }
                }
            }
        }
        loader.close()
    }

    public func ktv_loader(_ loader: KTVHCDataLoader!, didFailWithError error: (any Error)!) {
        guard let context = takePrepareContext(loader: loader) else {
            return
        }
        context.completionBlock(nil, error)
        loader.close()
    }

    public func ktv_loader(_ loader: KTVHCDataLoader!, didChangeProgress progress: Double) {
        guard let progressBlock = prepareContext(loader: loader)?.progressBlock else {
            return
        }

        let totalLength = loader.response.totalLength
        let loadedLength = loader.loadedLength
        progressBlock(progress, loadedLength, totalLength)
    }
}
