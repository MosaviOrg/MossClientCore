//
//  VideoCacheDownloadController.swift
//  MossClientNet
//

import Foundation
import MossClientCore
import MossKit

public final class VideoCacheDownloadController {
    public typealias AsyncCacheOperation = (@escaping KTVCacheService.PrepareProgressBlock) async throws -> URL
    public typealias ProgressHandler = (_ loadedLength: Int64, _ totalLength: Int64) -> Void
    public typealias KTVCacheCompletion = (_ videoURL: URL, _ cacheURL: URL?, _ error: Error?) -> Void
    public typealias AsyncCacheCompletion = (_ cacheURL: URL?, _ error: Error?) -> Void

    private var asyncCacheTask: Task<Void, Never>?
    private var preparingVideoURL: URL?
    private var progressHandler: ProgressHandler?
    private var operationID = 0

    private let progressUpdateLock = NSLock()
    private var pendingProgress: (loadedLength: Int64, totalLength: Int64, operationID: Int)?
    private var isProgressUpdateScheduled = false
    private let progressUpdateInterval: TimeInterval = 0.5

    public init() {}

    deinit {
        cancel()
    }

    public func startKTVCache(
        videoURL: URL,
        progress: @escaping ProgressHandler,
        completion: @escaping KTVCacheCompletion
    ) {
        cancel()
        operationID += 1
        let currentOperationID = operationID
        preparingVideoURL = videoURL
        progressHandler = progress

        // KTV issues the download request with the signature headers of the original remote URL.
        let headers = RemoteResourceRequestSigner.signedHeaders(url: videoURL)
        ktvCacheService.prepare(
            url: videoURL,
            headers: headers
        ) { [weak self] _, loadedLength, totalLength in
            self?.scheduleProgressUpdate(
                loadedLength: loadedLength,
                totalLength: totalLength,
                operationID: currentOperationID
            )
        } completionBlock: { [weak self] cacheURL, error in
            DispatchQueue.asyncMain { [weak self] in
                guard let self,
                      self.operationID == currentOperationID,
                      self.preparingVideoURL == videoURL else {
                    return
                }
                self.preparingVideoURL = nil
                self.progressHandler = nil
                if let error {
                    MSLogger.error("🛜🛜🛜 NetworkEnvironment: Video cache download failed: \(error)", category: .network)
                    completion(videoURL, nil, error)
                } else {
                    MSLogger.info("🛜🛜🛜 NetworkEnvironment: Video cache download success: \(String(describing: cacheURL))", category: .network)
                    // Download succeeded.
                    completion(videoURL, cacheURL, nil)
                }
            }
        }
    }

    public func startAsyncCache(
        operation: @escaping AsyncCacheOperation,
        progress: @escaping ProgressHandler,
        completion: @escaping AsyncCacheCompletion
    ) {
        cancel()
        operationID += 1
        let currentOperationID = operationID
        progressHandler = progress
        asyncCacheTask = Task { [weak self] in
            do {
                let cacheURL = try await operation { [weak self] _, loadedLength, totalLength in
                    self?.scheduleProgressUpdate(
                        loadedLength: loadedLength,
                        totalLength: totalLength,
                        operationID: currentOperationID
                    )
                }
                try Task.checkCancellation()
                DispatchQueue.asyncMain { [weak self] in
                    guard let self, self.operationID == currentOperationID else {
                        return
                    }
                    self.asyncCacheTask = nil
                    self.progressHandler = nil
                    progress(1, 1)
                    completion(cacheURL, nil)
                }
            } catch is CancellationError {
                DispatchQueue.asyncMain { [weak self] in
                    guard let self, self.operationID == currentOperationID else {
                        return
                    }
                    self.asyncCacheTask = nil
                    self.progressHandler = nil
                }
            } catch {
                DispatchQueue.asyncMain { [weak self] in
                    guard let self, self.operationID == currentOperationID else {
                        return
                    }
                    self.asyncCacheTask = nil
                    self.progressHandler = nil
                    completion(nil, error)
                }
            }
        }
    }

    public func cancel() {
        if let preparingVideoURL {
            ktvCacheService.closePrepare(url: preparingVideoURL)
        }
        operationID += 1
        preparingVideoURL = nil
        asyncCacheTask?.cancel()
        asyncCacheTask = nil
        progressHandler = nil

        progressUpdateLock.lock()
        pendingProgress = nil
        isProgressUpdateScheduled = false
        progressUpdateLock.unlock()
    }

    private func scheduleProgressUpdate(loadedLength: Int64, totalLength: Int64, operationID: Int) {
        progressUpdateLock.lock()
        pendingProgress = (loadedLength, totalLength, operationID)
        guard isProgressUpdateScheduled == false else {
            progressUpdateLock.unlock()
            return
        }
        isProgressUpdateScheduled = true
        progressUpdateLock.unlock()

        DispatchQueue.main.asyncAfter(deadline: .now() + progressUpdateInterval) { [weak self] in
            self?.flushPendingProgressUpdate()
        }
    }

    private func flushPendingProgressUpdate() {
        progressUpdateLock.lock()
        guard let progress = pendingProgress else {
            isProgressUpdateScheduled = false
            progressUpdateLock.unlock()
            return
        }
        pendingProgress = nil
        isProgressUpdateScheduled = false
        let progressHandler = self.progressHandler
        progressUpdateLock.unlock()

        guard self.operationID == progress.operationID else {
            return
        }
        // KTV callbacks may be far more frequent than the UI needs; only render the latest progress on a timer to reduce main-thread work.
        progressHandler?(progress.loadedLength, progress.totalLength)
    }
}
