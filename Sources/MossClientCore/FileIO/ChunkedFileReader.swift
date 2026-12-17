//
//  ChunkedFileReader.swift
//  MossClientCore
//

import Foundation

public struct FileChunkInfo {
    public let data: Data
    /// The zero-based chunk index.
    public let index: Int

    public init(data: Data, index: Int) {
        self.data = data
        self.index = index
    }
}

/// Reads a file in fixed-size chunks.
/// Chunk indices start at zero and increase sequentially.
public final class ChunkedFileReader {
    private struct State {
        var fileURL: URL
        var fileHandle: FileHandle
        /// Indices of chunks that have already been read.
        var readPosition: [Int]
        /// The total number of chunks.
        var chunkedCount: Int
    }

    private let chunkSize: UInt64
    private var state: State?

    private var fileHandle: FileHandle? {
        state?.fileHandle
    }

    /// The total number of chunks.
    public var chunkedCount: Int {
        state?.chunkedCount ?? 0
    }

    public init(chunkSize: UInt64) {
        self.chunkSize = chunkSize
    }

    /// Reads the next chunk that has not been read yet.
    /// - Returns: The chunk information, or `nil` once all chunks have been read.
    public func nextChunk() throws -> FileChunkInfo? {
        guard let fileHandle else {
            throw ChunkedFileReaderError.fileNotOpened
        }

        // Find the next unread chunk index.
        let index: Int
        do {
            index = try nextChunkIndex()
        } catch ChunkedFileReaderError.allChunksRead {
            return nil
        }

        // Compute the offset from the zero-based index.
        try fileHandle.seek(toOffset: UInt64(index) * chunkSize)

        // Read inside an autorelease pool so temporary data is released promptly,
        // avoiding memory buildup across chunks.
        let data: Data = try autoreleasepool {
            guard let chunkData = try fileHandle.read(
                upToCount: Int(chunkSize)
            ), !chunkData.isEmpty else {
                throw ChunkedFileReaderError.readFailed
            }
            return chunkData
        }

        // Mark this chunk as read.
        state?.readPosition.append(index)
        return FileChunkInfo(data: data, index: index)
    }

    /// Reads the chunk at the specified index.
    /// - Parameter index: The zero-based chunk index.
    /// - Returns: The chunk information.
    public func readChunk(at index: Int) throws -> FileChunkInfo {
        guard let fileHandle else {
            throw ChunkedFileReaderError.fileNotOpened
        }
        guard let state,
              index >= 0,
              index < state.chunkedCount else {
            throw ChunkedFileReaderError.invalidIndex
        }

        // Compute the offset from the zero-based index.
        try fileHandle.seek(toOffset: UInt64(index) * chunkSize)

        // Read the chunk data.
        let data: Data = try autoreleasepool {
            guard let chunkData = try fileHandle.read(
                upToCount: Int(chunkSize)
            ), !chunkData.isEmpty else {
                throw ChunkedFileReaderError.readFailed
            }
            return chunkData
        }

        // Mark this chunk as read.
        if !state.readPosition.contains(index) {
            self.state?.readPosition.append(index)
        }
        return FileChunkInfo(data: data, index: index)
    }

    /// Opens a file for chunked reading.
    /// - Parameters:
    ///   - fileURL: The file URL.
    ///   - readPosition: The zero-based indices already read during a resumed transfer.
    ///   - totalChunks: The known total number of chunks, used to avoid reading the file size again.
    public func openFile(
        fileURL: URL,
        readPosition: [Int] = [],
        totalChunks: Int? = nil
    ) throws {
        // Close any previously opened file.
        closeFile()

        // Verify that the file exists.
        guard FileManager.default.fileExists(atPath: fileURL.path) else {
            throw ChunkedFileReaderError.fileNotFound
        }

        let chunkedCount: Int
        if let totalChunks {
            chunkedCount = totalChunks
        } else {
            // Read the file size.
            let attributes = try FileManager.default.attributesOfItem(
                atPath: fileURL.path
            )
            guard let fileSize = attributes[.size] as? UInt64 else {
                throw ChunkedFileReaderError.fileSizeUnavailable
            }

            // Compute the total number of chunks.
            chunkedCount = Int(ceil(Double(fileSize) / Double(chunkSize)))
        }

        // Open the file handle.
        state = State(
            fileURL: fileURL,
            fileHandle: try FileHandle(forReadingFrom: fileURL),
            readPosition: readPosition,
            chunkedCount: chunkedCount
        )
    }

    /// Closes the file.
    public func closeFile() {
        try? state?.fileHandle.close()
        state = nil
    }

    /// Returns the index of the next chunk that has not been read yet.
    private func nextChunkIndex() throws -> Int {
        guard let state else {
            throw ChunkedFileReaderError.fileNotOpened
        }

        // Find the first unread zero-based chunk index.
        for index in 0..<state.chunkedCount
        where !state.readPosition.contains(index) {
            return index
        }
        throw ChunkedFileReaderError.allChunksRead
    }

    deinit {
        closeFile()
    }
}

public enum ChunkedFileReaderError: LocalizedError {
    case fileNotOpened
    case fileNotFound
    case fileSizeUnavailable
    case readFailed
    case allChunksRead
    case invalidIndex

    public var errorDescription: String? {
        switch self {
        case .fileNotOpened:
            return "File not opened"
        case .fileNotFound:
            return "File not found"
        case .fileSizeUnavailable:
            return "Unable to get file size"
        case .readFailed:
            return "Failed to read file"
        case .allChunksRead:
            return "All chunks have been read"
        case .invalidIndex:
            return "Invalid chunk index"
        }
    }
}
