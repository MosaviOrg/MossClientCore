//
//  FileUploadTask.swift
//  MossClientNet
//

import Combine
import Foundation
import MossNostrKit

// MARK: - Upload Task

/// File upload task
///
/// Why `@unchecked Sendable` is used:
/// - The `Sendable` protocol means the type can be safely passed across concurrency domains (e.g. between actors or Tasks)
/// - `@unchecked` tells the compiler to skip thread-safety checks; the developer guarantees safety manually
///
/// Thread-safety guarantees of this class:
/// - `requestContinuations`, `activeRequestIds`, `isCancelled`, and `runningTask` are protected by `requestLock` (NSLock)
/// - All other properties are `let` constants
final class FileUploadTask: @unchecked Sendable {
    let id: String
    let preparedPayload: FileUploadPreparedPayload
    let executionKind: FileUploadExecutionKind
    let encryption: FileUploadEncryption
    let userKeyPair: KeyPair
    let strategy: FileUploadStrategy

    /// Progress publisher
    let progressSubject: CurrentValueSubject<FileUploadProgress, Never>

    /// Callers that still care about the upload result.
    private var activeRequestIds: Set<String> = []

    /// Each caller's own waiting continuation.
    private var requestContinuations: [String: CheckedContinuation<FileUploadResult, Error>] = [:]
    private var terminalResult: Result<FileUploadResult, Error>?
    private let requestLock = NSLock()

    /// Whether it has been cancelled
    private var isCancelled = false

    /// The currently running Task
    private var runningTask: Task<FileUploadResult, Error>?

    var fileURL: URL {
        preparedPayload.sourceURL
    }

    var fileHash: String {
        preparedPayload.originalFileHash
    }

    var fileSize: UInt64 {
        preparedPayload.originalFileSize
    }

    init(
        id: String,
        preparedPayload: FileUploadPreparedPayload,
        executionKind: FileUploadExecutionKind,
        encryption: FileUploadEncryption,
        userKeyPair: KeyPair,
        strategy: FileUploadStrategy
    ) {
        self.id = id
        self.preparedPayload = preparedPayload
        self.executionKind = executionKind
        self.encryption = encryption
        self.userKeyPair = userKeyPair
        self.strategy = strategy

        // Each logical task holds one progress publisher; multiple callers subscribe to the same state.
        self.progressSubject = CurrentValueSubject<FileUploadProgress, Never>(.pending(taskId: id))
    }

    // MARK: - Request Management

    var isTaskCancelled: Bool {
        requestLock.lock()
        defer { requestLock.unlock() }
        return isCancelled
    }

    func setRunningTask(_ task: Task<FileUploadResult, Error>) {
        requestLock.lock()
        runningTask = task
        let shouldCancelTask = isCancelled
        requestLock.unlock()

        // If cancellation happens before the execution Task is bound, the underlying Task must be cancelled immediately and synchronously.
        if shouldCancelTask {
            task.cancel()
        }
    }

    func addRequest(_ requestId: String) {
        requestLock.lock()
        defer { requestLock.unlock() }

        guard terminalResult == nil, !isCancelled else { return }
        activeRequestIds.insert(requestId)
    }

    func addContinuation(
        requestId: String,
        _ continuation: CheckedContinuation<FileUploadResult, Error>
    ) {
        var resultToResume: Result<FileUploadResult, Error>?

        requestLock.lock()
        if let terminalResult {
            resultToResume = terminalResult
        } else if isCancelled || !activeRequestIds.contains(requestId) {
            resultToResume = .failure(FileUploadError.cancelled)
        } else {
            requestContinuations[requestId] = continuation
        }
        requestLock.unlock()

        if let resultToResume {
            resume(continuation, with: resultToResume)
        }
    }

    /// Cancels a single caller. Returns true when the underlying upload has no callers left and the task needs to be cancelled.
    func cancelRequest(_ requestId: String) -> Bool {
        var continuationToResume: CheckedContinuation<FileUploadResult, Error>?
        var taskToCancel: Task<FileUploadResult, Error>?
        var shouldCancelTask = false

        requestLock.lock()
        let wasActive = activeRequestIds.remove(requestId) != nil
        continuationToResume = requestContinuations.removeValue(forKey: requestId)

        if wasActive, activeRequestIds.isEmpty, terminalResult == nil, !isCancelled {
            isCancelled = true
            terminalResult = .failure(FileUploadError.cancelled)
            taskToCancel = runningTask
            shouldCancelTask = true
        }
        requestLock.unlock()

        if let continuationToResume {
            continuationToResume.resume(throwing: FileUploadError.cancelled)
        }

        if shouldCancelTask {
            taskToCancel?.cancel()
            progressSubject.send(.cancelled(taskId: id))
        }

        return shouldCancelTask
    }

    private func finish(with result: Result<FileUploadResult, Error>) -> [CheckedContinuation<FileUploadResult, Error>]? {
        requestLock.lock()
        defer { requestLock.unlock() }

        guard terminalResult == nil, !isCancelled else {
            return nil
        }

        terminalResult = result
        activeRequestIds.removeAll()
        let continuations = Array(requestContinuations.values)
        requestContinuations.removeAll()
        return continuations
    }

    private func resume(
        _ continuation: CheckedContinuation<FileUploadResult, Error>,
        with result: Result<FileUploadResult, Error>
    ) {
        switch result {
        case .success(let uploadResult):
            continuation.resume(returning: uploadResult)
        case .failure(let error):
            continuation.resume(throwing: error)
        }
    }

    // MARK: - Progress Update

    func updateProgress(_ progress: Double) {
        guard !isTaskCancelled else { return }
        progressSubject.send(.uploading(taskId: id, progress: progress))
    }

    func complete(with result: FileUploadResult) {
        guard let continuations = finish(with: .success(result)) else { return }

        progressSubject.send(.completed(taskId: id, result: result))
        for continuation in continuations {
            continuation.resume(returning: result)
        }
    }

    func fail(with error: Error) {
        guard let continuations = finish(with: .failure(error)) else { return }

        progressSubject.send(.failed(taskId: id, error: error))
        for continuation in continuations {
            continuation.resume(throwing: error)
        }
    }

    /// Checks in one place whether the logical task has been cancelled; called before switching upload stages.
    func checkCancelled() throws {
        if isTaskCancelled || Task.isCancelled {
            throw FileUploadError.cancelled
        }
    }

    func cancel() {
        var continuations: [CheckedContinuation<FileUploadResult, Error>] = []
        var taskToCancel: Task<FileUploadResult, Error>?
        var shouldCancelTask = false

        requestLock.lock()
        if !isCancelled {
            isCancelled = true
            terminalResult = .failure(FileUploadError.cancelled)
            activeRequestIds.removeAll()
            continuations = Array(requestContinuations.values)
            requestContinuations.removeAll()
            taskToCancel = runningTask
            shouldCancelTask = true
        }
        requestLock.unlock()

        guard shouldCancelTask else { return }

        taskToCancel?.cancel()
        progressSubject.send(.cancelled(taskId: id))
        for continuation in continuations {
            continuation.resume(throwing: FileUploadError.cancelled)
        }
    }
}
