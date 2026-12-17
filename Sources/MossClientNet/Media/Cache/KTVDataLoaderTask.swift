//
//  KTVDataLoaderTask.swift
//  MossClientNet
//

import Foundation
import KTVHTTPCache

final class KTVDataLoaderTask: NSObject, KTVHCDataLoaderDelegate {
    private let loader: KTVHCDataLoader
    private let progressBlock: KTVCacheService.PrepareProgressBlock?
    private let lock = NSLock()
    private var continuation: CheckedContinuation<Void, Error>?
    private var completed = false

    init?(request: KTVHCDataRequest, progressBlock: KTVCacheService.PrepareProgressBlock? = nil) {
        guard let loader = KTVHTTPCache.cacheLoader(with: request) else {
            return nil
        }
        self.loader = loader
        self.progressBlock = progressBlock
        super.init()
        self.loader.delegate = self
    }

    func load() async throws {
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                lock.lock()
                self.continuation = continuation
                lock.unlock()
                loader.prepare()
            }
        } onCancel: {
            self.finish(with: .failure(CancellationError()))
            self.loader.close()
        }
    }

    func ktv_loaderDidFinish(_ loader: KTVHCDataLoader!) {
        finish(with: .success(()))
    }

    func ktv_loader(_ loader: KTVHCDataLoader!, didFailWithError error: (any Error)!) {
        finish(with: .failure(error))
    }

    func ktv_loader(_ loader: KTVHCDataLoader!, didChangeProgress progress: Double) {
        let totalLength = loader.response.totalLength
        let loadedLength = loader.loadedLength
        progressBlock?(progress, loadedLength, totalLength)
    }

    private func finish(with result: Result<Void, Error>) {
        lock.lock()
        guard completed == false else {
            lock.unlock()
            return
        }
        completed = true
        let continuation = self.continuation
        self.continuation = nil
        lock.unlock()

        loader.close()
        switch result {
        case .success:
            continuation?.resume(returning: ())
        case .failure(let error):
            continuation?.resume(throwing: error)
        }
    }
}
