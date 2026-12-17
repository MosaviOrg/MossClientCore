//
//  MultipartUploadState.swift
//  MossClientNet
//

import Foundation

actor MultipartUploadState {
    /// Set of parts currently uploading; partNumber starts at 1.
    var uploadingParts: Set<Int> = []
    /// Set of completed upload partNumbers
    var completedChunks: Set<Int> = []
    /// Whether it has been cancelled
    var isCancelled: Bool = false
    /// Upload error
    var uploadError: Error?

    func addUploadingPart(_ partNumber: Int) {
        uploadingParts.insert(partNumber)
    }

    func removeUploadingPart(_ partNumber: Int) {
        uploadingParts.remove(partNumber)
    }

    func getUploadingCount() -> Int {
        return uploadingParts.count
    }

    func addCompletedChunk(_ partNumber: Int) {
        completedChunks.insert(partNumber)
    }

    func setCompletedChunks(_ partNumbers: [Int]) {
        completedChunks = Set(partNumbers)
    }

    func getCompletedCount() -> Int {
        return completedChunks.count
    }

    func cancel(with error: Error) {
        isCancelled = true
        uploadError = error
    }

    func checkCancelled() throws {
        if isCancelled {
            if let error = uploadError {
                throw error
            }
            throw MultipartUploadError.cancelled
        }
    }
}
