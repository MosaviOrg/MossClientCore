//
//  FileUploadService+TaskManagement.swift
//  MossClientNet
//

import Combine
import Foundation
import MossNostrKit

extension FileUploadService {
    /// Starts uploading a file (synchronous; does not wait for completion)
    /// Suitable when progress needs to be observed
    /// - Parameters:
    ///   - fileURL: The file path
    ///   - executionKind: Upload execution kind. When provided, it takes precedence in deciding whether to generate a thumbnail/cover.
    ///   - encryption: How the upload content is processed; defaults to the encrypted pipeline.
    /// - Returns: The taskId, used to observe progress and cancel the task globally
    public func startUpload(
        fileURL: URL,
        executionKind: FileUploadExecutionKind? = nil,
        encryption: FileUploadEncryption = .encrypted
    ) throws -> String {
        let handle = try startUploadRequest(
            fileURL: fileURL,
            executionKind: executionKind,
            encryption: encryption
        )
        return handle.taskId
    }

    /// Starts uploading a file and returns a caller-level cancellation handle.
    /// - Returns: A handle whose taskId is used to observe progress and whose requestId isolates cancellation.
    public func startUploadRequest(
        fileURL: URL,
        executionKind: FileUploadExecutionKind? = nil,
        encryption: FileUploadEncryption = .encrypted
    ) throws -> FileUploadRequestHandle {
        let taskContext = try initUploadTask(
            fileURL: fileURL,
            executionKind: executionKind,
            encryption: encryption
        )
        let task = taskContext.task

        if taskContext.isNewTask {
            // Only newly created tasks need to be enqueued; reused tasks share the existing execution.
            _Concurrency.Task {
                await self.enqueueTask(task)
            }
        }

        return taskContext.handle
    }

    /// Uploads a file (asynchronous; waits for completion)
    /// Suitable when progress does not need to be observed and only the result is needed
    /// - Parameters:
    ///   - fileURL: The file path
    ///   - executionKind: Upload execution kind. When provided, it takes precedence in deciding whether to generate a thumbnail/cover.
    ///   - encryption: How the upload content is processed; defaults to the encrypted pipeline.
    /// - Returns: The upload result
    public func upload(
        fileURL: URL,
        executionKind: FileUploadExecutionKind? = nil,
        encryption: FileUploadEncryption = .encrypted
    ) async throws -> FileUploadResult {
        let taskContext = try initUploadTask(
            fileURL: fileURL,
            executionKind: executionKind,
            encryption: encryption
        )
        let task = taskContext.task
        let handle = taskContext.handle

        if taskContext.isNewTask {
            // Enqueue and wait for completion.
            await enqueueTask(task)
        }

        if Task.isCancelled {
            await cancel(handle: handle)
            throw CancellationError()
        }

        return try await withTaskCancellationHandler {
            return try await waitForTask(handle, task: task)
        } onCancel: {
            _Concurrency.Task {
                await FileUploadService.shared.cancel(handle: handle)
            }
        }
    }

    /// Uploads a single plaintext file with the given user key, without modifying the current account's global configuration.
    public func uploadPlainFile(
        fileURL: URL,
        keyPair: KeyPair
    ) async throws -> FileUploadResult {
        guard FileManager.default.fileExists(atPath: fileURL.path) else {
            throw FileUploadError.fileNotFound
        }

        let configuration = try FileUploadEnvironment.requiredConfiguration()
        let preparedAsset = try PlainUploadPreparedAsset.prepare(
            fileURL: fileURL,
            configuration: configuration
        )
        let uploader = PlainMultipartUploader(
            .init(keyPair: keyPair, preparedAsset: preparedAsset)
        )
        let result = try await uploader.upload()
        return FileUploadResult(
            downloadPath: result.downloadPath,
            thumbnailDownloadPath: nil,
            fileId: result.fileId,
            originalFileHash: result.originalFileHash,
            fileKey: nil
        )
    }

    /// Result of task initialization, indicating whether the current call created a new task.
    struct InitUploadTaskContext {
        let task: FileUploadTask
        let handle: FileUploadRequestHandle
        let isNewTask: Bool
    }

    /// Initializes an upload task (shared logic).
    /// - Returns: The task and a flag indicating whether it was newly created.
    func initUploadTask(
        fileURL: URL,
        executionKind: FileUploadExecutionKind?,
        encryption: FileUploadEncryption
    ) throws -> InitUploadTaskContext {
        guard let userKeyPair else {
            throw FileUploadError.invalidKeyPair
        }

        guard FileManager.default.fileExists(atPath: fileURL.path) else {
            throw FileUploadError.fileNotFound
        }

        let configuration = try FileUploadEnvironment.requiredConfiguration()
        configureQueuesIfNeeded(configuration: configuration)

        let resolvedExecutionKind = resolveExecutionKind(for: fileURL, executionKind: executionKind)
        // Prepare the current physical file only once; the rest of the upload pipeline shares this result.
        let preparedPayload = try prepareUploadPayload(
            fileURL: fileURL,
            executionKind: resolvedExecutionKind,
            encryption: encryption,
            configuration: configuration
        )
        let taskId = buildTaskId(
            originalFileHash: preparedPayload.originalFileHash,
            executionKind: resolvedExecutionKind,
            encryption: encryption
        )
        let requestId = UUID().uuidString
        let handle = FileUploadRequestHandle(taskId: taskId, requestId: requestId)

        if let existingTask = allTasks[taskId] {
            logInfo("Reusing existing task: \(taskId)")
            existingTask.addRequest(requestId)
            return InitUploadTaskContext(task: existingTask, handle: handle, isNewTask: false)
        }

        let strategy = selectStrategy(
            fileSize: preparedPayload.originalFileSize,
            configuration: configuration
        )
        let task = FileUploadTask(
            id: taskId,
            preparedPayload: preparedPayload,
            executionKind: resolvedExecutionKind,
            encryption: encryption,
            userKeyPair: userKeyPair,
            strategy: strategy
        )
        task.addRequest(requestId)

        allTasks[task.id] = task
        progressPublishers[task.id] = task.progressSubject

        return InitUploadTaskContext(task: task, handle: handle, isNewTask: true)
    }

    /// Returns the task's progress publisher.
    public func progressPublisher(for taskId: String) -> AnyPublisher<FileUploadProgress, Never>? {
        return progressPublishers[taskId]?.eraseToAnyPublisher()
    }

    /// Cancels the given task.
    public func cancel(taskId: String) async {
        guard let task = allTasks[taskId] else { return }
        task.cancel()

        /* Crosses actor boundary */
        switch task.strategy {
        case .normal:
            await normalQueue?.cancel(taskId: taskId)
        case .chunked:
            await chunkedQueue?.cancel(taskId: taskId)
        }

        cleanupTask(taskId: taskId)
    }

    /// Cancels a single caller. The underlying upload task is cancelled only when the last caller cancels.
    public func cancel(handle: FileUploadRequestHandle) async {
        guard let task = allTasks[handle.taskId] else { return }
        guard task.cancelRequest(handle.requestId) else { return }

        /* Crosses actor boundary */
        switch task.strategy {
        case .normal:
            await normalQueue?.cancel(taskId: handle.taskId)
        case .chunked:
            await chunkedQueue?.cancel(taskId: handle.taskId)
        }

        cleanupTask(taskId: handle.taskId)
    }

    /// Cancels all tasks.
    public func cancelAll() async {
        for task in allTasks.values {
            task.cancel()
        }

        /* Crosses actor boundary */
        await normalQueue?.cancelAll()
        await chunkedQueue?.cancelAll()

        for taskId in Array(allTasks.keys) {
            cleanupTask(taskId: taskId)
        }
    }

    /// Returns the task status.
    public func status(for taskId: String) -> FileUploadStatus? {
        return progressPublishers[taskId]?.value.status
    }

    /// Waits for the task to complete.
    func waitForTask(
        _ handle: FileUploadRequestHandle,
        task: FileUploadTask
    ) async throws -> FileUploadResult {
        return try await withCheckedThrowingContinuation { continuation in
            /* Cross-thread: multiple callers may add continuations on different threads */
            task.addContinuation(requestId: handle.requestId, continuation)
        }
    }

    private func enqueueTask(_ task: FileUploadTask) async {
        switch task.strategy {
        case .normal:
            /* task crosses actor boundary: FileUploadService -> FileUploadQueue */
            guard let normalQueue else {
                task.fail(with: FileUploadEnvironmentError.missingConfiguration)
                cleanupTask(taskId: task.id)
                return
            }
            await normalQueue.enqueue(task)
        case .chunked:
            /* task crosses actor boundary: FileUploadService -> FileUploadQueue */
            guard let chunkedQueue else {
                task.fail(with: FileUploadEnvironmentError.missingConfiguration)
                cleanupTask(taskId: task.id)
                return
            }
            await chunkedQueue.enqueue(task)
        }
    }
}
