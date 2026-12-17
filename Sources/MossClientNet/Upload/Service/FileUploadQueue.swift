//
//  FileUploadQueue.swift
//  MossClientNet
//

import Foundation

actor FileUploadQueue {
    /// Maximum concurrency
    let maxConcurrent: Int

    /// Pending tasks
    private var pendingTasks: [FileUploadTask] = []

    /// Running tasks [taskId: task]
    private var runningTasks: [String: FileUploadTask] = [:]

    /// Task executor
    private let executor: (FileUploadTask) async throws -> FileUploadResult

    init(maxConcurrent: Int, executor: @escaping (FileUploadTask) async throws -> FileUploadResult) {
        self.maxConcurrent = maxConcurrent
        self.executor = executor
    }

    // MARK: - Public Methods

    /// Enqueues a task
    func enqueue(_ task: FileUploadTask) {
        // The queue layer guarantees as a safeguard that the same taskId is scheduled only once.
        guard runningTasks[task.id] == nil else { return }
        guard !pendingTasks.contains(where: { $0.id == task.id }) else { return }

        pendingTasks.append(task)
        scheduleNext()
    }

    /// Returns the running or pending task for the given taskId
    func task(for taskId: String) -> FileUploadTask? {
        if let running = runningTasks[taskId] {
            return running
        }
        return pendingTasks.first { $0.id == taskId }
    }

    /// Cancels the given task
    func cancel(taskId: String) {
        // Remove from the pending queue
        if let index = pendingTasks.firstIndex(where: { $0.id == taskId }) {
            let task = pendingTasks.remove(at: index)
            task.cancel()
            return
        }

        // Cancel the running task
        if let task = runningTasks[taskId] {
            task.cancel()
            runningTasks.removeValue(forKey: taskId)
            scheduleNext()
        }
    }

    /// Cancels all tasks
    func cancelAll() {
        // Cancel pending tasks
        for task in pendingTasks {
            task.cancel()
        }
        pendingTasks.removeAll()

        // Cancel running tasks
        for (_, task) in runningTasks {
            task.cancel()
        }
        runningTasks.removeAll()
    }

    /// Returns the number of running tasks
    func runningCount() -> Int {
        return runningTasks.count
    }

    /// Returns the number of pending tasks
    func pendingCount() -> Int {
        return pendingTasks.count
    }

    // MARK: - Private Methods

    private func scheduleNext() {
        guard runningTasks.count < maxConcurrent else { return }
        guard !pendingTasks.isEmpty else { return }

        let task = pendingTasks.removeFirst()

        // Check whether it has been cancelled
        guard !task.isTaskCancelled else {
            scheduleNext()
            return
        }

        runningTasks[task.id] = task

        // Start executing the task
        let runningTask = Task {
            do {
                let result = try await executor(task)
                taskCompleted(task: task)
                return result
            } catch {
                taskCompleted(task: task)
                throw error
            }
        }
        task.setRunningTask(runningTask)
    }

    private func taskCompleted(task: FileUploadTask) {
        if runningTasks[task.id] === task {
            runningTasks.removeValue(forKey: task.id)
        }
        scheduleNext()
    }
}
