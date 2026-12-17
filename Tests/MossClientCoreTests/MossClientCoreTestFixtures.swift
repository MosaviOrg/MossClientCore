//
//  MossClientCoreTestFixtures.swift
//  MossClientCore
//

import Foundation
@testable import MossClientCore

/// Shared inputs used across MossClientCore unit tests.
enum MossClientCoreTestFixtures {
    static let derivationSalt = Data(
        repeating: 0x11,
        count: FileCryptoConstants.derivationSaltSize
    )
    static let fileKey = Data(
        repeating: 0x7A,
        count: FileCryptoConstants.fileKeySize
    )
    static let wrongFileKey = Data(
        repeating: 0xEF,
        count: FileCryptoConstants.fileKeySize
    )
    static let baseNonce = Data(
        repeating: 0xCD,
        count: FileCryptoConstants.baseNonceSize
    )

    static func temporaryDirectory(named name: String) -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent(
            "\(name)-\(UUID().uuidString)",
            isDirectory: true
        )
    }
}
