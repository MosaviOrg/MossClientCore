//
//  FileCryptoDemoView.swift
//  MossClientCoreExample
//

import MossClientCore
import SwiftUI
import UIKit
import UniformTypeIdentifiers

struct FileCryptoDemoView: View {
    @StateObject private var viewModel = FileCryptoDemoViewModel()
    @State private var isImporterPresented = false
    @State private var isFileKeyRevealed = false
    @State private var shareItem: FileCryptoDemoShareItem?

    var body: some View {
        NavigationView {
            Form {
                sourceSection
                configurationSection
                actionsSection
                statusSection

                if let result = viewModel.encryptionResult {
                    encryptionResultSection(result)
                }

                if let result = viewModel.decryptionResult {
                    decryptionResultSection(result)
                }

                if !viewModel.logs.isEmpty {
                    logSection
                }
            }
            .navigationTitle("File Crypto")
            .navigationBarTitleDisplayMode(.inline)
        }
        .navigationViewStyle(.stack)
        .fileImporter(
            isPresented: $isImporterPresented,
            allowedContentTypes: [.data],
            allowsMultipleSelection: false,
            onCompletion: viewModel.handleFileImport
        )
        .sheet(item: $shareItem) { item in
            FileCryptoDemoActivityView(activityItems: [item.url])
        }
    }

    private var sourceSection: some View {
        Section("Source File") {
            Button {
                isImporterPresented = true
            } label: {
                Label("Choose File", systemImage: "doc.badge.plus")
            }
            .disabled(viewModel.state.isBusy)

            if let url = viewModel.selectedFileURL {
                FileCryptoDemoMetadataRow(
                    title: "Name",
                    value: url.lastPathComponent
                )
                if let size = viewModel.selectedFileSize {
                    FileCryptoDemoMetadataRow(
                        title: "Size",
                        value: ByteCountFormatter.string(
                            fromByteCount: Int64(size),
                            countStyle: .file
                        )
                    )
                }
                FileCryptoDemoPathView(title: "Imported Path", url: url)
            } else {
                Text("Choose any file from Files or iCloud Drive.")
                    .foregroundColor(.secondary)
            }
        }
    }

    private var configurationSection: some View {
        Section("Encryption Configuration") {
            Picker("Chunk Size", selection: $viewModel.chunkSize) {
                ForEach(FileCryptoDemoChunkSize.allCases) { option in
                    Text(option.title).tag(option)
                }
            }

            Picker("Salt", selection: $viewModel.saltMode) {
                ForEach(FileCryptoDemoSaltMode.allCases) { mode in
                    Text(mode.title).tag(mode)
                }
            }
            .pickerStyle(.segmented)

            if let saltHex = viewModel.saltHex {
                FileCryptoDemoMetadataRow(
                    title: "Salt",
                    value: saltHex,
                    monospaced: true
                )
            }
        }
        .disabled(viewModel.state.isBusy)
    }

    private var actionsSection: some View {
        Section("Actions") {
            Button {
                viewModel.encrypt()
            } label: {
                Label("Encrypt File", systemImage: "lock")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .disabled(!viewModel.canEncrypt)

            Button {
                viewModel.decrypt()
            } label: {
                Label("Decrypt and Verify", systemImage: "lock.open")
                    .frame(maxWidth: .infinity)
            }
            .disabled(!viewModel.canDecrypt)

            Button {
                viewModel.verifyWrongKeyIsRejected()
            } label: {
                Label(
                    "Verify Wrong Key Rejection",
                    systemImage: "key.slash"
                )
                .frame(maxWidth: .infinity)
            }
            .disabled(!viewModel.canDecrypt)
        }
    }

    private var statusSection: some View {
        Section("Status") {
            HStack(spacing: 10) {
                Image(systemName: statusSymbol)
                    .foregroundColor(statusColor)
                Text(viewModel.state.title)
            }

            if viewModel.state.isBusy {
                ProgressView(value: viewModel.progress)
            }

            if let passed = viewModel.wrongKeyCheckSucceeded {
                Label(
                    passed
                        ? "Wrong File Key was rejected"
                        : "Wrong File Key was accepted",
                    systemImage: passed
                        ? "checkmark.shield"
                        : "xmark.shield"
                )
                .foregroundColor(passed ? .green : .red)
            }
        }
    }

    private func encryptionResultSection(
        _ result: FileEncryptionResult
    ) -> some View {
        Section("Encryption Result") {
            FileCryptoDemoMetadataRow(
                title: "File ID",
                value: result.fileId,
                monospaced: true
            )
            FileCryptoDemoMetadataRow(
                title: "Original Hash",
                value: result.originalFileHash,
                monospaced: true
            )
            FileCryptoDemoMetadataRow(
                title: "Chunks",
                value: String(result.header.totalChunks)
            )
            FileCryptoDemoMetadataRow(
                title: "Chunk Size",
                value: ByteCountFormatter.string(
                    fromByteCount: Int64(result.header.chunkSize),
                    countStyle: .file
                )
            )
            FileCryptoDemoMetadataRow(
                title: "Encrypted Size",
                value: ByteCountFormatter.string(
                    fromByteCount: Int64(result.encryptedFileSize),
                    countStyle: .file
                )
            )

            if let fileKey = viewModel.fileKeyHex {
                VStack(alignment: .leading, spacing: 8) {
                    Text("File Key")
                        .font(.caption)
                        .foregroundColor(.secondary)
                    Text(
                        isFileKeyRevealed
                            ? fileKey
                            : maskedFileKey(fileKey)
                    )
                    .font(.system(.caption, design: .monospaced))
                    .textSelection(.enabled)

                    HStack {
                        Button(
                            isFileKeyRevealed ? "Hide" : "Reveal"
                        ) {
                            isFileKeyRevealed.toggle()
                        }
                        Button("Copy") {
                            UIPasteboard.general.string = fileKey
                        }
                    }
                    .buttonStyle(.borderless)
                }
            }

            FileCryptoDemoPathView(
                title: "Encrypted Path",
                url: result.encryptedFileURL
            )

            Button("Share Encrypted File") {
                shareItem = FileCryptoDemoShareItem(
                    url: result.encryptedFileURL
                )
            }
        }
    }

    private func decryptionResultSection(
        _ result: FileDecryptionResult
    ) -> some View {
        Section("Decryption Result") {
            if let hash = result.originalFileHash {
                FileCryptoDemoMetadataRow(
                    title: "Decrypted Hash",
                    value: hash,
                    monospaced: true
                )
            }

            if let verified = viewModel.verificationSucceeded {
                Label(
                    verified ? "Original and decrypted hashes match" :
                        "Hash verification failed",
                    systemImage: verified
                        ? "checkmark.seal.fill"
                        : "xmark.seal.fill"
                )
                .foregroundColor(verified ? .green : .red)
            }

            FileCryptoDemoPathView(
                title: "Decrypted Path",
                url: result.decryptedFileURL
            )

            Button("Share Decrypted File") {
                shareItem = FileCryptoDemoShareItem(
                    url: result.decryptedFileURL
                )
            }
        }
    }

    private var logSection: some View {
        Section("Log") {
            ForEach(Array(viewModel.logs.enumerated()), id: \.offset) {
                _, message in
                Text(message)
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
        }
    }

    private var statusSymbol: String {
        switch viewModel.state {
        case .verified:
            return "checkmark.circle.fill"
        case .failed:
            return "xmark.circle.fill"
        case .importing, .encrypting, .decrypting:
            return "arrow.triangle.2.circlepath"
        default:
            return "circle"
        }
    }

    private var statusColor: Color {
        switch viewModel.state {
        case .verified:
            return .green
        case .failed:
            return .red
        case .importing, .encrypting, .decrypting:
            return .blue
        default:
            return .secondary
        }
    }

    private func maskedFileKey(_ key: String) -> String {
        guard key.count > 16 else {
            return key
        }
        return "\(key.prefix(8))…\(key.suffix(8))"
    }
}

private struct FileCryptoDemoMetadataRow: View {
    let title: String
    let value: String
    var monospaced = false

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.caption)
                .foregroundColor(.secondary)
            Text(value)
                .font(
                    monospaced
                        ? .system(.caption, design: .monospaced)
                        : .body
                )
                .textSelection(.enabled)
        }
    }
}

private struct FileCryptoDemoPathView: View {
    let title: String
    let url: URL

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.caption)
                .foregroundColor(.secondary)
            Text(url.path)
                .font(.system(.caption, design: .monospaced))
                .foregroundColor(.secondary)
                .textSelection(.enabled)
        }
    }
}

private struct FileCryptoDemoShareItem: Identifiable {
    let url: URL

    var id: URL { url }
}

private struct FileCryptoDemoActivityView: UIViewControllerRepresentable {
    let activityItems: [Any]

    func makeUIViewController(
        context: Context
    ) -> UIActivityViewController {
        UIActivityViewController(
            activityItems: activityItems,
            applicationActivities: nil
        )
    }

    func updateUIViewController(
        _ uiViewController: UIActivityViewController,
        context: Context
    ) {}
}
