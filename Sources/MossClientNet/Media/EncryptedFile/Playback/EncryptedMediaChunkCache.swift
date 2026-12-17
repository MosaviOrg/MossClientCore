//
//  EncryptedMediaChunkCache.swift
//  MossClientNet
//

import Foundation

/// In-memory cache of plaintext chunks. Only keeps hot chunks during playback and never writes plaintext files to disk.
final class EncryptedMediaChunkCache {
    private let maxPlaintextBytes: Int
    private let lock = NSLock()
    private var chunks: [Int: Data] = [:]
    private var accessOrder: [Int] = []
    private var plaintextByteCount = 0

    init(maxPlaintextBytes: Int) {
        self.maxPlaintextBytes = maxPlaintextBytes
    }

    func cachedChunk(at chunkIndex: Int) -> Data? {
        lock.encryptedMediaSync {
            guard let cached = chunks[chunkIndex] else {
                return nil
            }
            markChunkAccessedLocked(chunkIndex)
            return cached
        }
    }

    func storeChunk(_ chunkData: Data, at chunkIndex: Int) {
        lock.encryptedMediaSync {
            if let existing = chunks[chunkIndex] {
                plaintextByteCount -= existing.count
            }
            chunks[chunkIndex] = chunkData
            plaintextByteCount += chunkData.count
            markChunkAccessedLocked(chunkIndex)
            trimChunkCacheLocked()
        }
    }

    func removeAll() {
        lock.encryptedMediaSync {
            chunks.removeAll()
            accessOrder.removeAll()
            plaintextByteCount = 0
        }
    }

    private func markChunkAccessedLocked(_ chunkIndex: Int) {
        accessOrder.removeAll { $0 == chunkIndex }
        accessOrder.append(chunkIndex)
    }

    private func trimChunkCacheLocked() {
        while plaintextByteCount > maxPlaintextBytes,
              let oldestChunkIndex = accessOrder.first {
            accessOrder.removeFirst()
            guard let removed = chunks.removeValue(forKey: oldestChunkIndex) else {
                continue
            }
            plaintextByteCount -= removed.count
        }
    }
}
