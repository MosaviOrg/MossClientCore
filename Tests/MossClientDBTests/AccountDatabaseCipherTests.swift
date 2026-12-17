//
//  MossClientCoreTests.swift
//  MossClientCore
//

import Foundation
import WCDBSwift
import XCTest
@testable import MossClientDB

/// Verifies shared database security behavior.
final class MossClientCoreTests: XCTestCase {
    private var temporaryDirectory: URL!

    override func setUpWithError() throws {
        temporaryDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent(
                "MossClientCoreTests-\(UUID().uuidString)",
                isDirectory: true
            )
        try FileManager.default.createDirectory(
            at: temporaryDirectory,
            withIntermediateDirectories: true
        )
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: temporaryDirectory)
        temporaryDirectory = nil
    }

    /// Verifies that an encrypted account database can be reopened only with
    /// its original cipher key, not with a wrong or missing key.
    func testAccountDatabaseRequiresMatchingCipherKey() throws {
        let database = Database(at: temporaryDirectory.appendingPathComponent("account.db"))
        let cipherKey = Data("account-private-key".utf8)
        let wrongCipherKey = Data("wrong-private-key".utf8)
        let tableName = "cipher_probe"
        let createTable = StatementCreateTable()
            .create(table: tableName)
            .with(
                columns: ColumnDef(
                    with: Column(named: "value"),
                    and: .text
                )
            )

        AccountDatabaseCipher.apply(cipherKey, to: database)
        try database.exec(createTable)

        database.close()
        AccountDatabaseCipher.apply(wrongCipherKey, to: database)
        XCTAssertThrowsError(try database.isTableExists(tableName))

        database.close()
        AccountDatabaseCipher.apply(nil, to: database)
        XCTAssertThrowsError(try database.isTableExists(tableName))

        database.close()
        AccountDatabaseCipher.apply(cipherKey, to: database)
        XCTAssertTrue(try database.isTableExists(tableName))

        database.close()
    }
}
