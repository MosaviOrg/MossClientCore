//
//  EncryptedMediaLocalCache.swift
//  MossClientNet
//

import CryptoKit
import Foundation

/// Manages local plaintext cache paths for downloaded encrypted files.
enum EncryptedMediaLocalCache {
    private enum Directory {
        static let image = "image"
        static let file = "file"
    }

    private static func cacheRootDirectory() -> URL {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("encrypted_media", isDirectory: true)
            .appendingPathComponent(NetworkEnvironment.currentPubkey ?? "anonymous", isDirectory: true)
    }

    /// The cache key is derived from the remote file path; account isolation is handled by the parent directory.
    private static func cacheKey(for filePath: String) -> String {
        SHA256.hash(data: Data(filePath.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    private static func cachedFileURL(directory: String, filePath: String) -> URL {
        let root = cacheRootDirectory().appendingPathComponent(directory, isDirectory: true)
        let fileName = EncryptedMediaPathBuilder.fileName(from: filePath)
        let pathExtension = URL(fileURLWithPath: fileName).pathExtension
        let key = cacheKey(for: filePath)
        let cacheFileName = pathExtension.isEmpty ? key : key + "." + pathExtension
        return root.appendingPathComponent(cacheFileName, isDirectory: false)
    }

    static func ensureParentDirectory(for fileURL: URL) throws {
        try FileManager.default.createDirectory(
            at: fileURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
    }

    static func imageURL(filePath: String) -> URL {
        cachedFileURL(directory: Directory.image, filePath: filePath)
    }

    static func fileURL(filePath: String) -> URL {
        cachedFileURL(directory: Directory.file, filePath: filePath)
    }
}
