//
//  EncryptedMediaNetworkSupport.swift
//  MossClientNet
//

import Foundation
import MossClientCore

final class EncryptedMediaChunkTaskDelegate: NSObject, URLSessionDataDelegate {
    private let plan: EncryptedFileChunkRangePlan
    private let parser: EncryptedFileChunkParser
    private let continuation: AsyncThrowingStream<EncryptedFileChunk, Error>.Continuation
    private let finishLock = NSLock()
    private var response: URLResponse?
    private var receivedByteCount = 0
    private var isFinished = false

    init(
        plan: EncryptedFileChunkRangePlan,
        continuation: AsyncThrowingStream<EncryptedFileChunk, Error>.Continuation
    ) {
        self.plan = plan
        self.parser = EncryptedFileChunkParser(plan: plan)
        self.continuation = continuation
    }

    func urlSession(
        _ session: URLSession,
        dataTask: URLSessionDataTask,
        didReceive response: URLResponse,
        completionHandler: @escaping (URLSession.ResponseDisposition) -> Void
    ) {
        self.response = response
        do {
            try validateResponseHeader(response)
            completionHandler(.allow)
        } catch {
            finish(throwing: error)
            completionHandler(.cancel)
        }
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        receivedByteCount += data.count
        do {
            for chunk in try parser.append(data) {
                continuation.yield(chunk)
            }
        } catch {
            finish(throwing: error)
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        defer { session.invalidateAndCancel() }
        if isFinishedRequest {
            return
        }
        if let error {
            finish(throwing: error)
            return
        }
        guard response != nil else {
            finish(throwing: EncryptedMessageError.invalidHTTPResponse)
            return
        }
        guard receivedByteCount == plan.encryptedLength else {
            finish(throwing: EncryptedMessageError.invalidRangeResponse)
            return
        }
        do {
            try parser.finish()
            finish()
        } catch FileCryptoError.incompleteEncryptedChunkData {
            finish(throwing: EncryptedMessageError.invalidRangeResponse)
        } catch {
            finish(throwing: error)
        }
    }

    private var isFinishedRequest: Bool {
        finishLock.encryptedMediaSync { isFinished }
    }

    private func validateResponseHeader(_ response: URLResponse) throws {
        guard let httpResponse = response as? HTTPURLResponse else {
            throw EncryptedMessageError.invalidHTTPResponse
        }
        guard httpResponse.statusCode == 206 else {
            throw EncryptedMessageError.invalidHTTPStatus(httpResponse.statusCode)
        }
        guard let contentRange = httpHeaderValue("Content-Range", in: httpResponse),
              EncryptedRemoteDownloadService.contentRangeMatches(
                contentRange,
                expectedRange: plan.encryptedRange
              )
        else {
            throw EncryptedMessageError.invalidRangeResponse
        }
    }

    private func httpHeaderValue(_ name: String, in response: HTTPURLResponse) -> String? {
        for (key, value) in response.allHeaderFields {
            guard String(describing: key).caseInsensitiveCompare(name) == .orderedSame else {
                continue
            }
            return String(describing: value)
        }
        return nil
    }

    private func finish(throwing error: Error? = nil) {
        let shouldFinish = finishLock.encryptedMediaSync { () -> Bool in
            guard isFinished == false else {
                return false
            }
            isFinished = true
            return true
        }
        guard shouldFinish else {
            return
        }
        if let error {
            continuation.finish(throwing: error)
        } else {
            continuation.finish()
        }
    }
}

final class EncryptedMediaNetworkTaskHolder: @unchecked Sendable {
    private let lock = NSLock()
    private var task: URLSessionDataTask?
    private var session: URLSession?
    private var isCancelled = false

    func set(task: URLSessionDataTask, session: URLSession) {
        let shouldCancel = lock.encryptedMediaSync { () -> Bool in
            guard isCancelled == false else {
                return true
            }
            self.task = task
            self.session = session
            return false
        }
        if shouldCancel {
            task.cancel()
            session.invalidateAndCancel()
        }
    }

    func cancel() {
        let pending = lock.encryptedMediaSync { () -> (URLSessionDataTask?, URLSession?) in
            isCancelled = true
            return (task, session)
        }
        pending.0?.cancel()
        pending.1?.invalidateAndCancel()
    }
}
