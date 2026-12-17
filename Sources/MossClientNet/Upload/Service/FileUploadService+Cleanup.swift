//
//  FileUploadService+Cleanup.swift
//  MossClientNet
//

import Foundation

extension FileUploadService {
    /// Cleans up the task.
    func cleanupTask(taskId: String) {
        allTasks.removeValue(forKey: taskId)
        progressPublishers.removeValue(forKey: taskId)
    }

    /// Cleans up temporary files.
    func cleanupTempFileIfNeeded(_ fileURL: URL) {
        guard shouldCleanupTempFile(fileURL) else { return }

        do {
            try FileManager.default.removeItem(at: fileURL)
            logInfo("Cleaned up temporary file: \(fileURL.path)")
        } catch {
            logError("Failed to clean up temporary file: \(error)")
        }
    }

    /// Determines whether the file is a temporary file.
    /// - Parameter fileURL: The file path
    /// - Returns: Whether it should be cleaned up
    func shouldCleanupTempFile(_ fileURL: URL) -> Bool {
        let path = fileURL.path

        // Check whether it is in the temporary or caches directory.
        if path.contains("/tmp/") || path.contains("/Caches/") {
            return true
        }

        // Check the system temporary directory.
        let tempDir = NSTemporaryDirectory()
        if path.hasPrefix(tempDir) {
            return true
        }

        return false
    }
}
