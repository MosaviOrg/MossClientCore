//
//  RecallAuthorizationTests.swift
//  MossClientDBTests
//

import Foundation
import WCDBSwift
import XCTest
@testable import MossClientDB

/// Only the sender of a message can recall it.
final class RecallAuthorizationTests: XCTestCase {
    private let author = String(repeating: "a", count: 64)
    private let otherMember = String(repeating: "b", count: 64)
    private let wrapper = String(repeating: "c", count: 64)

    func testAuthorCanRecall() {
        XCTAssertTrue(RecallAuthorization.isAuthorized(deleterPubkey: author, messageAuthor: author))
    }

    func testOtherUserCannotRecall() {
        XCTAssertFalse(RecallAuthorization.isAuthorized(deleterPubkey: otherMember, messageAuthor: author))
    }

    func testGroupRecallSignedByMessageWrapperIsAccepted() {
        XCTAssertTrue(
            RecallAuthorization.isAuthorized(
                deleterPubkey: wrapper,
                messageAuthor: author,
                wrapperPubkeys: [wrapper]
            )
        )
    }

    func testGroupRecallSignedByAnotherWrapperIsRejected() {
        XCTAssertFalse(
            RecallAuthorization.isAuthorized(
                deleterPubkey: otherMember,
                messageAuthor: author,
                wrapperPubkeys: [wrapper]
            )
        )
    }

    /// Local recalls and records from earlier versions have no deleter and keep the old behavior.
    func testRecordWithoutDeleterKeepsLegacyBehavior() {
        XCTAssertTrue(RecallAuthorization.isAuthorized(deleterPubkey: nil, messageAuthor: author))
        XCTAssertTrue(RecallAuthorization.isAuthorized(deleterPubkey: "", messageAuthor: author))
    }
}

/// The new columns are added to existing tables and old rows stay readable.
final class RecallSchemaMigrationTests: XCTestCase {
    private var directory: URL!
    private var database: Database!

    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("RecallSchemaMigrationTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        database = Database(at: directory.appendingPathComponent("user.db"))
    }

    override func tearDownWithError() throws {
        database.close()
        try? FileManager.default.removeItem(at: directory)
    }

    func testDeletedEventTableGainsDeleterColumn() throws {
        let table = DatabaseTableName.deletedEvent
        try database.exec(
            StatementCreateTable().create(table: table).with(
                columns:
                    ColumnDef(with: Column(named: "id"), and: .text),
                    ColumnDef(with: Column(named: "chat_id"), and: .text),
                    ColumnDef(with: Column(named: "created_at"), and: .integer64)
            )
        )
        try database.exec(
            StatementInsert().insert(intoTable: table)
                .columns(Column(named: "id"), Column(named: "chat_id"), Column(named: "created_at"))
                .values("legacy", "chat", 1)
        )

        try database.create(table: table, of: DeletedEventEntity.self)

        let legacy: DeletedEventEntity? = try database.getObject(
            fromTable: table,
            where: DeletedEventEntity.Properties.id == "legacy"
        )
        XCTAssertEqual(legacy?.chatId, "chat")
        XCTAssertNil(legacy?.deleterPubkey)

        try database.insert(
            DeletedEventEntity(id: "new", chatId: "chat", createdAt: 2, deleterPubkey: "deleter"),
            intoTable: table
        )
        let inserted: DeletedEventEntity? = try database.getObject(
            fromTable: table,
            where: DeletedEventEntity.Properties.id == "new"
        )
        XCTAssertEqual(inserted?.deleterPubkey, "deleter")
    }

    func testGiftWrapRecordTableGainsWrapperPubkeyColumn() throws {
        let table = DatabaseTableName.giftWrapRecord
        try database.exec(
            StatementCreateTable().create(table: table).with(
                columns:
                    ColumnDef(with: Column(named: "rumor_id"), and: .text),
                    ColumnDef(with: Column(named: "gift_wrap_id"), and: .text),
                    ColumnDef(with: Column(named: "wrapper_private_key"), and: .text)
            )
        )
        try database.exec(
            StatementInsert().insert(intoTable: table)
                .columns(Column(named: "rumor_id"), Column(named: "gift_wrap_id"), Column(named: "wrapper_private_key"))
                .values("rumor", "wrap", "")
        )

        try database.create(table: table, of: GiftWrapRecordEntity.self)

        let legacy: GiftWrapRecordEntity? = try database.getObject(
            fromTable: table,
            where: GiftWrapRecordEntity.Properties.rumorId == "rumor"
        )
        XCTAssertEqual(legacy?.giftWrapId, "wrap")
        XCTAssertNil(legacy?.wrapperPubkey)
    }
}
