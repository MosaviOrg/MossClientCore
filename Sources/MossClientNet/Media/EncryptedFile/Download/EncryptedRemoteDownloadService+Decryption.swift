//
//  EncryptedRemoteDownloadService+Decryption.swift
//  MossClientNet
//

import Foundation

extension EncryptedRemoteDownloadService {
    func downloadDecryptedFile(
        path: String,
        fileKey: Data,
        expectedFileHash: String? = nil,
        destinationURL: URL,
        transportPolicy: EncryptedMediaTransportPolicy,
        progressBlock: KTVCacheService.PrepareProgressBlock? = nil
    ) async throws -> URL {
        if FileManager.default.fileExists(atPath: destinationURL.path) {
            return destinationURL
        }
        try EncryptedMediaLocalCache.ensureParentDirectory(for: destinationURL)

        let encryptedArtifact = try await downloadEncryptedFile(
            path: path,
            transportPolicy: transportPolicy,
            progressBlock: progressBlock
        )
        try Task.checkCancellation()
        defer {
            if encryptedArtifact.requiresCleanup {
                try? FileManager.default.removeItem(at: encryptedArtifact.fileURL)
            }
        }

        let temporaryDecryptedURL = buildTemporaryDecryptedFileURL(destinationURL: destinationURL)
        defer { try? FileManager.default.removeItem(at: temporaryDecryptedURL) }

        // SEC-170: always hash the plaintext; when the sender's file hash is
        // known, a mismatch (for example a truncated file) is rejected.
        _ = try decryptor.decryptFile(
            sourceURL: encryptedArtifact.fileURL,
            destinationURL: temporaryDecryptedURL,
            fileKey: fileKey,
            verifyHash: true,
            expectedFileHash: expectedFileHash
        )
        try Task.checkCancellation()
        return try moveTemporaryDecryptedFile(temporaryDecryptedURL, to: destinationURL)
    }

    private func buildTemporaryDecryptedFileURL(destinationURL: URL) -> URL {
        let fileName = destinationURL.lastPathComponent.isEmpty
            ? UUID().uuidString
            : destinationURL.lastPathComponent
        return destinationURL.deletingLastPathComponent()
            .appendingPathComponent(".\(fileName).\(UUID().uuidString).tmp")
    }

    private func moveTemporaryDecryptedFile(_ temporaryURL: URL, to destinationURL: URL) throws -> URL {
        if FileManager.default.fileExists(atPath: destinationURL.path) {
            return destinationURL
        }
        do {
            try FileManager.default.moveItem(at: temporaryURL, to: destinationURL)
            return destinationURL
        } catch {
            if FileManager.default.fileExists(atPath: destinationURL.path) {
                return destinationURL
            }
            throw error
        }
    }
}
