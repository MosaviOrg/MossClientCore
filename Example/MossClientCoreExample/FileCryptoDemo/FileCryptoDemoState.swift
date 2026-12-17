//
//  FileCryptoDemoState.swift
//  MossClientCoreExample
//

import Foundation
import MossClientCore

enum FileCryptoDemoState: Equatable {
    case idle
    case importing
    case ready
    case encrypting
    case encrypted
    case decrypting
    case verified
    case failed(String)

    var title: String {
        switch self {
        case .idle:
            return "Select a file to begin"
        case .importing:
            return "Importing file"
        case .ready:
            return "Ready to encrypt"
        case .encrypting:
            return "Encrypting"
        case .encrypted:
            return "Encryption complete"
        case .decrypting:
            return "Decrypting"
        case .verified:
            return "Decrypted file verified"
        case let .failed(message):
            return message
        }
    }

    var isBusy: Bool {
        switch self {
        case .importing, .encrypting, .decrypting:
            return true
        default:
            return false
        }
    }
}

enum FileCryptoDemoChunkSize: String, CaseIterable, Identifiable {
    case defaultSize
    case media

    var id: Self { self }

    var title: String {
        switch self {
        case .defaultSize:
            return "Default (5 MB)"
        case .media:
            return "Media (1 MB)"
        }
    }

    var bytes: UInt64 {
        switch self {
        case .defaultSize:
            return FileCryptoConstants.defaultChunkSize
        case .media:
            return FileCryptoConstants.mediaChunkSize
        }
    }
}

enum FileCryptoDemoSaltMode: String, CaseIterable, Identifiable {
    case random
    case fixed

    var id: Self { self }

    var title: String {
        switch self {
        case .random:
            return "Random"
        case .fixed:
            return "Fixed"
        }
    }
}
