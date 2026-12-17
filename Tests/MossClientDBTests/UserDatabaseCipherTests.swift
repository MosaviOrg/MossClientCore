//
//  UserDatabaseCipherTests.swift
//  MossClientDBTests
//

import Foundation
import WCDBSwift
import XCTest
@testable import MossClientDB

/// Verifies account database key derivation and fail-closed opening.
final class UserDatabaseCipherTests: XCTestCase {
    private let privateKey = "5c0c523f52a5b6fad39ed2403092df8cebc36318b39383bca6c00808626fab3a"
    private let pubkey = "a8d1560d1ba8d12e8c5d2b5f9c0a4fa1d3d4f35f8d2a1c4e3b6a7f8e9d0c1b2a"
    private let probeTable = "cipher_probe"
    private var temporaryDirectory: URL!

    override func setUpWithError() throws {
        temporaryDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent("UserDatabaseCipherTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: temporaryDirectory, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: temporaryDirectory)
        temporaryDirectory = nil
    }

    // MARK: - Key derivation

    func testDerivedKeyIsStableAndNotThePrivateKey() throws {
        let key = try AccountDatabaseCipher.deriveKey(privateKey: privateKey, pubkey: pubkey)

        XCTAssertEqual(key.count, 32)
        XCTAssertEqual(key, try AccountDatabaseCipher.deriveKey(privateKey: privateKey, pubkey: pubkey))
        XCTAssertEqual(
            key,
            try AccountDatabaseCipher.deriveKey(privateKey: privateKey.uppercased(), pubkey: pubkey.uppercased())
        )
        XCTAssertNotEqual(key, Data(privateKey.utf8))
        XCTAssertNil(key.range(of: Data(privateKey.utf8)))
    }

    func testDerivedKeyIsBoundToAccount() throws {
        let key = try AccountDatabaseCipher.deriveKey(privateKey: privateKey, pubkey: pubkey)
        let otherPubkey = try AccountDatabaseCipher.deriveKey(privateKey: privateKey, pubkey: String(pubkey.reversed()))
        let otherPrivateKey = try AccountDatabaseCipher.deriveKey(
            privateKey: String(privateKey.reversed()),
            pubkey: pubkey
        )

        XCTAssertNotEqual(key, otherPubkey)
        XCTAssertNotEqual(key, otherPrivateKey)
    }

    func testDeriveKeyRejectsInvalidPrivateKey() {
        for invalid in ["", "abc", "zz", "nsec1qqqq"] {
            XCTAssertThrowsError(try AccountDatabaseCipher.deriveKey(privateKey: invalid, pubkey: pubkey)) { error in
                XCTAssertEqual(error as? AccountDatabaseCipher.CipherError, .invalidPrivateKey)
            }
        }
    }

    // MARK: - Opening

    func testNewDatabaseIsEncryptedWithDerivedKey() throws {
        let path = databasePath()
        let database = try UserDatabaseHelper.openDatabase(
            atPath: path, pubkey: pubkey, privateKey: privateKey, cipherEnabled: true
        )
        try createProbeTable(in: database)
        database.close()

        XCTAssertFalse(AccountDatabaseCipher.hasPlaintextHeader(atPath: path))
        XCTAssertFalse(try canReadProbeTable(atPath: path, key: nil))
        XCTAssertFalse(try canReadProbeTable(atPath: path, key: Data(privateKey.utf8)))
        XCTAssertTrue(try canReadProbeTable(
            atPath: path,
            key: AccountDatabaseCipher.deriveKey(privateKey: privateKey, pubkey: pubkey)
        ))

        let reopened = try UserDatabaseHelper.openDatabase(
            atPath: path, pubkey: pubkey, privateKey: privateKey, cipherEnabled: true
        )
        XCTAssertTrue(try reopened.isTableExists(probeTable))
        reopened.close()
    }

    func testExistingPlaintextDatabaseIsNotOpenedAndIsKept() throws {
        let path = databasePath()
        try makeDatabase(atPath: path, key: nil)
        XCTAssertTrue(AccountDatabaseCipher.hasPlaintextHeader(atPath: path))

        XCTAssertThrowsError(try UserDatabaseHelper.openDatabase(
            atPath: path, pubkey: pubkey, privateKey: privateKey, cipherEnabled: true
        )) { error in
            XCTAssertEqual(error as? AccountDatabaseCipher.CipherError, .cannotOpen)
        }
        XCTAssertTrue(FileManager.default.fileExists(atPath: path))
        XCTAssertTrue(try canReadProbeTable(atPath: path, key: nil))
    }

    func testDatabaseKeyedWithRawPrivateKeyIsNotOpenedAndIsKept() throws {
        let path = databasePath()
        try makeDatabase(atPath: path, key: Data(privateKey.utf8))

        XCTAssertThrowsError(try UserDatabaseHelper.openDatabase(
            atPath: path, pubkey: pubkey, privateKey: privateKey, cipherEnabled: true
        )) { error in
            XCTAssertEqual(error as? AccountDatabaseCipher.CipherError, .cannotOpen)
        }
        XCTAssertTrue(FileManager.default.fileExists(atPath: path))
    }

    func testDatabaseOfAnotherAccountIsNotOpened() throws {
        let path = databasePath()
        let otherPrivateKey = String(privateKey.reversed())
        try makeDatabase(
            atPath: path,
            key: AccountDatabaseCipher.deriveKey(privateKey: otherPrivateKey, pubkey: pubkey)
        )

        XCTAssertThrowsError(try UserDatabaseHelper.openDatabase(
            atPath: path, pubkey: pubkey, privateKey: privateKey, cipherEnabled: true
        )) { error in
            XCTAssertEqual(error as? AccountDatabaseCipher.CipherError, .cannotOpen)
        }
    }

    func testInvalidPrivateKeyFailsWithoutCreatingDatabase() {
        let path = databasePath()

        XCTAssertThrowsError(try UserDatabaseHelper.openDatabase(
            atPath: path, pubkey: pubkey, privateKey: "", cipherEnabled: true
        )) { error in
            XCTAssertEqual(error as? AccountDatabaseCipher.CipherError, .invalidPrivateKey)
        }
        XCTAssertFalse(FileManager.default.fileExists(atPath: path))
    }

    func testCipherDisabledOpensPlaintextDatabase() throws {
        let path = databasePath()
        let database = try UserDatabaseHelper.openDatabase(
            atPath: path, pubkey: pubkey, privateKey: privateKey, cipherEnabled: false
        )
        try createProbeTable(in: database)
        database.close()

        XCTAssertTrue(AccountDatabaseCipher.hasPlaintextHeader(atPath: path))
    }

    func testCipherIsAvailableInTestProcess() throws {
        let database = Database(at: databasePath())
        XCTAssertTrue(try AccountDatabaseCipher.isCipherAvailable(on: database))
        database.close()
    }

    // MARK: - Helpers

    private func databasePath() -> String {
        temporaryDirectory.appendingPathComponent("database.db").path
    }

    private func createProbeTable(in database: Database) throws {
        let createTable = StatementCreateTable()
            .create(table: probeTable)
            .with(columns: ColumnDef(with: Column(named: "value"), and: .text))
        try database.exec(createTable)
    }

    private func makeDatabase(atPath path: String, key: Data?) throws {
        let database = Database(at: path)
        AccountDatabaseCipher.apply(key, to: database)
        try createProbeTable(in: database)
        database.close()
    }

    private func canReadProbeTable(atPath path: String, key: Data?) throws -> Bool {
        let database = Database(at: path)
        defer { database.close() }
        AccountDatabaseCipher.apply(key, to: database)
        return (try? database.isTableExists(probeTable)) ?? false
    }
}
