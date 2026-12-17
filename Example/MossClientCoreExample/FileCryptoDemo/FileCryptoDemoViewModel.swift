//
//  FileCryptoDemoViewModel.swift
//  MossClientCoreExample
//

import Combine
import Foundation
import MossClientCore
import Security

@MainActor
final class FileCryptoDemoViewModel: ObservableObject {
    @Published private(set) var state: FileCryptoDemoState = .idle
    @Published private(set) var progress = 0.0
    @Published private(set) var selectedFileURL: URL?
    @Published private(set) var selectedFileSize: UInt64?
    @Published private(set) var encryptionResult: FileEncryptionResult?
    @Published private(set) var decryptionResult: FileDecryptionResult?
    @Published private(set) var verificationSucceeded: Bool?
    @Published private(set) var wrongKeyCheckSucceeded: Bool?
    @Published private(set) var saltHex: String?
    @Published private(set) var logs: [String] = []

    @Published var chunkSize: FileCryptoDemoChunkSize = .defaultSize
    @Published var saltMode: FileCryptoDemoSaltMode = .random

    private let fileStore = FileCryptoDemoFileStore()

    var canEncrypt: Bool {
        selectedFileURL != nil && !state.isBusy
    }

    var canDecrypt: Bool {
        encryptionResult != nil && !state.isBusy
    }

    var fileKeyHex: String? {
        encryptionResult?.fileKey.hexEncodedString
    }

    func handleFileImport(_ result: Result<[URL], Error>) {
        switch result {
        case let .success(urls):
            guard let url = urls.first else {
                fail(with: "No file was selected.")
                return
            }
            importFile(from: url)
        case let .failure(error):
            fail(with: error.localizedDescription)
        }
    }

    func encrypt() {
        guard let sourceURL = selectedFileURL else {
            fail(with: "Select a source file before encrypting.")
            return
        }

        let selectedChunkSize = chunkSize.bytes
        let selectedSaltMode = saltMode
        state = .encrypting
        progress = 0
        encryptionResult = nil
        decryptionResult = nil
        verificationSucceeded = nil
        wrongKeyCheckSucceeded = nil
        appendLog("Encryption started.")

        Task {
            do {
                let salt = try Self.makeSalt(for: selectedSaltMode)
                let destinationURL =
                    try fileStore.encryptedFileURL(for: sourceURL)
                saltHex = salt.hexEncodedString

                let result = try await Task.detached(
                    priority: .userInitiated
                ) { [weak self] in
                    let encryptor = FileChunkEncryptor(
                        chunkSize: selectedChunkSize
                    )
                    return try encryptor.encryptFile(
                        sourceURL: sourceURL,
                        destinationURL: destinationURL,
                        saltBytes: salt
                    ) { completed, total in
                        let value = total > 0
                            ? Double(completed + 1) / Double(total)
                            : 1
                        Task { @MainActor [weak self] in
                            self?.progress = value
                        }
                    }
                }.value

                encryptionResult = result
                progress = 1
                state = .encrypted
                appendLog(
                    "Encryption completed: \(result.header.totalChunks) chunks."
                )
            } catch {
                fail(with: error.localizedDescription)
            }
        }
    }

    func decrypt() {
        guard let sourceURL = selectedFileURL,
              let encryptionResult
        else {
            fail(with: "Encrypt a file before decrypting.")
            return
        }

        state = .decrypting
        progress = 0
        decryptionResult = nil
        verificationSucceeded = nil
        appendLog("Decryption started.")

        Task {
            do {
                let destinationURL =
                    try fileStore.decryptedFileURL(for: sourceURL)
                let result = try await Task.detached(
                    priority: .userInitiated
                ) { [weak self] in
                    try FileChunkDecryptor().decryptFile(
                        sourceURL: encryptionResult.encryptedFileURL,
                        destinationURL: destinationURL,
                        fileKey: encryptionResult.fileKey,
                        verifyHash: true
                    ) { completed, total in
                        let value = total > 0
                            ? Double(completed + 1) / Double(total)
                            : 1
                        Task { @MainActor [weak self] in
                            self?.progress = value
                        }
                    }
                }.value

                let isVerified =
                    result.originalFileHash
                    == encryptionResult.originalFileHash
                decryptionResult = result
                verificationSucceeded = isVerified
                progress = 1

                if isVerified {
                    state = .verified
                    appendLog("Hash verification succeeded.")
                } else {
                    fail(with: "The decrypted file hash does not match.")
                }
            } catch {
                fail(with: error.localizedDescription)
            }
        }
    }

    func verifyWrongKeyIsRejected() {
        guard let encryptionResult else {
            fail(with: "Encrypt a file before testing a wrong key.")
            return
        }

        wrongKeyCheckSucceeded = nil
        appendLog("Wrong File Key check started.")
        let returnState = state

        Task {
            var destinationURL: URL?
            do {
                let outputURL = try fileStore.wrongKeyOutputURL()
                destinationURL = outputURL
                var wrongKey = encryptionResult.fileKey
                wrongKey[wrongKey.startIndex] ^= 0xFF

                _ = try await Task.detached(priority: .userInitiated) {
                    try FileChunkDecryptor().decryptFile(
                        sourceURL: encryptionResult.encryptedFileURL,
                        destinationURL: outputURL,
                        fileKey: wrongKey
                    )
                }.value

                wrongKeyCheckSucceeded = false
                fail(with: "Decryption unexpectedly accepted a wrong key.")
            } catch {
                if let destinationURL {
                    try? fileStore.removeItemIfPresent(at: destinationURL)
                }
                wrongKeyCheckSucceeded = true
                state = returnState
                appendLog("Wrong File Key was rejected as expected.")
            }
        }
    }

    private func importFile(from externalURL: URL) {
        state = .importing
        progress = 0
        selectedFileURL = nil
        selectedFileSize = nil
        encryptionResult = nil
        decryptionResult = nil
        verificationSucceeded = nil
        wrongKeyCheckSucceeded = nil
        saltHex = nil
        logs = ["Importing \(externalURL.lastPathComponent)."]

        Task {
            do {
                let imported = try await Task.detached(
                    priority: .userInitiated
                ) { [fileStore] in
                    let url = try fileStore.importFile(from: externalURL)
                    return (
                        url,
                        try fileStore.fileSize(at: url)
                    )
                }.value

                selectedFileURL = imported.0
                selectedFileSize = imported.1
                state = .ready
                appendLog("File imported into the Example workspace.")
            } catch {
                fail(with: error.localizedDescription)
            }
        }
    }

    private func appendLog(_ message: String) {
        logs.append(message)
    }

    private func fail(with message: String) {
        state = .failed(message)
        progress = 0
        appendLog("Error: \(message)")
    }

    private static func makeSalt(
        for mode: FileCryptoDemoSaltMode
    ) throws -> Data {
        switch mode {
        case .fixed:
            return Data(
                repeating: 0x11,
                count: FileCryptoConstants.derivationSaltSize
            )
        case .random:
            return try secureRandomData(
                count: FileCryptoConstants.derivationSaltSize
            )
        }
    }

    private static func secureRandomData(count: Int) throws -> Data {
        var data = Data(count: count)
        let status = data.withUnsafeMutableBytes { buffer in
            guard let address = buffer.baseAddress else {
                return errSecParam
            }
            return SecRandomCopyBytes(
                kSecRandomDefault,
                buffer.count,
                address
            )
        }
        guard status == errSecSuccess else {
            throw NSError(
                domain: NSOSStatusErrorDomain,
                code: Int(status)
            )
        }
        return data
    }

}

private extension Data {
    var hexEncodedString: String {
        map { String(format: "%02x", $0) }.joined()
    }
}
