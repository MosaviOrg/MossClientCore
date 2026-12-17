//
//  FileCryptoDemoFileStore.swift
//  MossClientCoreExample
//

import Foundation

struct FileCryptoDemoFileStore: Sendable {
    let workspaceURL: URL

    init(
        workspaceURL: URL = FileManager.default.temporaryDirectory
            .appendingPathComponent(
                "MossClientCoreExample",
                isDirectory: true
            )
    ) {
        self.workspaceURL = workspaceURL
    }

    func importFile(from sourceURL: URL) throws -> URL {
        try resetWorkspace()

        let didAccessSecurityScope =
            sourceURL.startAccessingSecurityScopedResource()
        defer {
            if didAccessSecurityScope {
                sourceURL.stopAccessingSecurityScopedResource()
            }
        }

        let fileName = sourceURL.lastPathComponent.isEmpty
            ? "source"
            : sourceURL.lastPathComponent
        let destinationURL = workspaceURL.appendingPathComponent(
            fileName,
            isDirectory: false
        )
        try FileManager.default.copyItem(
            at: sourceURL,
            to: destinationURL
        )
        return destinationURL
    }

    func encryptedFileURL(for sourceURL: URL) throws -> URL {
        try prepareWorkspace()
        let destinationURL = workspaceURL.appendingPathComponent(
            "\(sourceURL.lastPathComponent).moss",
            isDirectory: false
        )
        try removeItemIfPresent(at: destinationURL)
        return destinationURL
    }

    func decryptedFileURL(for sourceURL: URL) throws -> URL {
        try prepareWorkspace()
        let destinationURL = workspaceURL.appendingPathComponent(
            "decrypted-\(sourceURL.lastPathComponent)",
            isDirectory: false
        )
        try removeItemIfPresent(at: destinationURL)
        return destinationURL
    }

    func wrongKeyOutputURL() throws -> URL {
        try prepareWorkspace()
        let destinationURL = workspaceURL.appendingPathComponent(
            "wrong-key-output",
            isDirectory: false
        )
        try removeItemIfPresent(at: destinationURL)
        return destinationURL
    }

    func removeItemIfPresent(at url: URL) throws {
        guard FileManager.default.fileExists(atPath: url.path) else {
            return
        }
        try FileManager.default.removeItem(at: url)
    }

    func fileSize(at url: URL) throws -> UInt64 {
        let attributes = try FileManager.default.attributesOfItem(
            atPath: url.path
        )
        return attributes[.size] as? UInt64 ?? 0
    }

    private func resetWorkspace() throws {
        try removeItemIfPresent(at: workspaceURL)
        try prepareWorkspace()
    }

    private func prepareWorkspace() throws {
        try FileManager.default.createDirectory(
            at: workspaceURL,
            withIntermediateDirectories: true
        )
    }
}
