//
//  FileUploadService.swift
//  MossClientNet
//

import Combine
import MossClientCore
import Foundation
import MossNostrKit

/*
 Usage:

 // Option A: asynchronous upload (waits for completion, no progress observation needed)
 let result = try await FileUploadService.shared.upload(
     fileURL: url
 )
 print("Upload completed: \(result.fileUrl)")

 // Option B: synchronous upload (progress observation needed)
 // 1. Call the synchronous method to start the upload and get the caller handle
 let handle = try await FileUploadService.shared.startUploadRequest(
     fileURL: url
 )
 let taskId = handle.taskId

 // 2. Observe progress
 if let publisher = await FileUploadService.shared.progressPublisher(for: taskId) {
     publisher
         .receive(on: DispatchQueue.main)
         .sink { progress in
             print("Status: \(progress.status), progress: \(progress.progress)%")
             if progress.status == .completed, let result = progress.result {
                 print("Upload completed: \(result.fileUrl)")
             }
         }
         .store(in: &cancellables)
 }

 // 3. Cancel the upload
 await FileUploadService.shared.cancel(handle: handle)
 */

public actor FileUploadService {
    public static let shared = FileUploadService()

    var userKeyPair: KeyPair?

    // MARK: - Queues

    /// The queue is initialized with the configuration injected via `FileUploadEnvironment` before the first upload.
    var normalQueue: FileUploadQueue?
    var chunkedQueue: FileUploadQueue?

    // MARK: - Task Management

    /// All tasks [taskId: task].
    var allTasks: [String: FileUploadTask] = [:]

    /// Progress publishers [taskId: publisher].
    var progressPublishers: [String: CurrentValueSubject<FileUploadProgress, Never>] = [:]

    // MARK: - Initialization

    private init() {}

    /// Initializes the upload queue with the unified environment configuration; once created, the queue keeps its original concurrency parameters.
    func configureQueuesIfNeeded(
        configuration: FileUploadEnvironment.Configuration
    ) {
        if normalQueue == nil {
            /* task is passed across threads from the FileUploadQueue actor into this closure */
            normalQueue = FileUploadQueue(
                maxConcurrent: configuration.normalUploadConcurrentCount
            ) { [weak self] task in
                guard let self else { throw FileUploadError.missingInstance }
                return try await self.performNormalUpload(task: task)
            }
        }

        if chunkedQueue == nil {
            /* task is passed across threads from the FileUploadQueue actor into this closure */
            chunkedQueue = FileUploadQueue(
                maxConcurrent: configuration.chunkedUploadConcurrentCount
            ) { [weak self] task in
                guard let self else { throw FileUploadError.missingInstance }
                return try await self.performChunkedUpload(task: task)
            }
        }
    }

    // MARK: - Public Methods

    public func clearConfig() {
        userKeyPair = nil
    }

    public func configure(userKeyPair: KeyPair) {
        self.userKeyPair = userKeyPair
    }

    // MARK: - Logging

    func logInfo(_ message: String) {
        MSLogger.info("📤 FileUploadService: \(message)", category: .network)
    }

    func logError(_ message: String) {
        MSLogger.error("📤 FileUploadService: \(message)", category: .network)
    }
}
