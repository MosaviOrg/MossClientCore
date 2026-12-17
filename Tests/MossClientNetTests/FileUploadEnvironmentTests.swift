//
//  FileUploadEnvironmentTests.swift
//  MossClientNetTests
//

import Foundation
import MossClientCore
@testable import MossClientNet
import XCTest

final class FileUploadEnvironmentTests: XCTestCase {
    private var environmentDelegate: ResourceRequestTestDelegate!

    override func setUp() {
        super.setUp()
        environmentDelegate = ResourceRequestTestDelegate()
        NetworkEnvironment.setDelegate(environmentDelegate)
    }

    override func tearDown() {
        environmentDelegate = nil
        super.tearDown()
    }

    func testPreparedAssetReadsLatestEnvironmentSalt() throws {
        let fileURL = try makeTemporaryFile()
        defer { try? FileManager.default.removeItem(at: fileURL) }

        environmentDelegate.encryptedFileSalt = hexString(Data(repeating: 0x11, count: FileCryptoConstants.derivationSaltSize))
        let firstAsset = try UploadPreparedAsset.prepare(
            fileURL: fileURL,
            configuration: configuration
        )

        environmentDelegate.encryptedFileSalt = hexString(Data(repeating: 0x22, count: FileCryptoConstants.derivationSaltSize))
        let secondAsset = try UploadPreparedAsset.prepare(
            fileURL: fileURL,
            configuration: configuration
        )

        XCTAssertNotEqual(firstAsset.fileId, secondAsset.fileId)
        XCTAssertNotEqual(firstAsset.fileKey, secondAsset.fileKey)
    }

    func testPreparedAssetReportsUnavailableEnvironmentSalt() throws {
        let fileURL = try makeTemporaryFile()
        defer { try? FileManager.default.removeItem(at: fileURL) }

        XCTAssertThrowsError(
            try UploadPreparedAsset.prepare(
                fileURL: fileURL,
                configuration: configuration
            )
        ) { error in
            guard case .saltUnavailable = error as? FileCryptoError else {
                return XCTFail("Unexpected error: \(error)")
            }
        }
    }

    private var configuration: FileUploadEnvironment.Configuration {
        FileUploadEnvironment.Configuration(
            videoCryptoChunkSize: FileCryptoConstants.mediaChunkSize,
            uploadPartSize: FileCryptoConstants.defaultChunkSize,
            normalUploadConcurrentCount: 3,
            chunkedUploadConcurrentCount: 1,
            multipartConcurrentCountPerFile: 5
        )
    }

    private func makeTemporaryFile() throws -> URL {
        let fileURL = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
        try Data("file-upload-environment".utf8).write(to: fileURL)
        return fileURL
    }

    private func hexString(_ data: Data) -> String {
        return data.map { String(format: "%02x", $0) }.joined()
    }
}
