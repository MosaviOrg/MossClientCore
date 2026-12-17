//
//  PendingRecallTests.swift
//  MossClientDBTests
//

import Foundation
import WCDBSwift
import XCTest
@testable import MossClientDB

/// Recalls that arrive before their message: a forged one must not hide the sender's real one.
final class PendingRecallTests: XCTestCase {
    private let author = String(repeating: "a", count: 64)
    private let otherMember = String(repeating: "b", count: 64)
    private let wrapper = String(repeating: "c", count: 64)
    private let messageId = String(repeating: "1", count: 64)
    private var accountPubkey: String!

    override func setUpWithError() throws {
        DatabaseEnvironment.configure(shouldEnableCipher: false, errorReporter: { _ in })
        accountPubkey = "pending-recall-tests-\(UUID().uuidString)"
        try UserDatabaseHelper.shared.open(pubkey: accountPubkey, privateKey: String(repeating: "f", count: 64))
        UserDatabaseHelper.shared.createTables()
    }

    override func tearDownWithError() throws {
        UserDatabaseHelper.shared.clear()
        UserDatabaseHelper.deleteUserDatabase(pubkey: accountPubkey)
    }

    func testForgedRecallArrivingFirstDoesNotHideRealRecall() throws {
        let opr = DeletedEventOpr.shared
        try opr.insertPending(chatId: author, id: messageId, createdAt: 10, deleterPubkey: otherMember)
        try opr.insertPending(chatId: author, id: messageId, createdAt: 11, deleterPubkey: author)

        opr.resolvePendingRecalls(messageId: messageId, messageAuthor: author)

        XCTAssertEqual(try recallRecord()?.deleterPubkey, author)
        XCTAssertEqual(try pendingCount(), 0)
    }

    func testOnlyForgedRecallIsDropped() throws {
        let opr = DeletedEventOpr.shared
        try opr.insertPending(chatId: author, id: messageId, createdAt: 10, deleterPubkey: otherMember)

        opr.resolvePendingRecalls(messageId: messageId, messageAuthor: author)

        XCTAssertNil(try recallRecord())
        XCTAssertNil(opr.find(id: messageId))
        XCTAssertEqual(try pendingCount(), 0)
    }

    func testGroupRecallSignedByMessageWrapperIsApplied() throws {
        try GiftWrapRecordOpr.shared.insert(
            rumorId: messageId,
            giftWrapId: String(repeating: "2", count: 64),
            wrapperPubkey: wrapper
        )
        let opr = DeletedEventOpr.shared
        try opr.insertPending(chatId: "group", id: messageId, createdAt: 10, deleterPubkey: otherMember)
        try opr.insertPending(chatId: "group", id: messageId, createdAt: 11, deleterPubkey: wrapper)

        opr.resolvePendingRecalls(messageId: messageId, messageAuthor: author)

        XCTAssertEqual(try recallRecord()?.deleterPubkey, wrapper)
    }

    /// Records written by the previous version straight into deletedEvent are still checked.
    func testUnauthorizedRecordFromEarlierVersionIsRemoved() throws {
        let opr = DeletedEventOpr.shared
        try opr.insert(chatId: author, id: messageId, createdAt: 10, deleterPubkey: otherMember)

        opr.resolvePendingRecalls(messageId: messageId, messageAuthor: author)

        XCTAssertNil(opr.find(id: messageId))
    }

    func testRecallWithoutDeleterIsKept() throws {
        let opr = DeletedEventOpr.shared
        try opr.insert(chatId: author, id: messageId, createdAt: 10)

        opr.resolvePendingRecalls(messageId: messageId, messageAuthor: author)

        XCTAssertNotNil(opr.find(id: messageId))
    }

    private func recallRecord() throws -> DeletedEventEntity? {
        try DeletedEventOpr.shared.database.getObject(
            fromTable: DatabaseTableName.deletedEvent,
            where: DeletedEventEntity.Properties.id == messageId
        )
    }

    private func pendingCount() throws -> Int {
        let rows: [PendingRecallEntity] = try DeletedEventOpr.shared.database.getObjects(
            fromTable: DatabaseTableName.pendingRecall,
            where: PendingRecallEntity.Properties.id == messageId
        )
        return rows.count
    }
}

/// A service deletion only touches the chats its p tags address.
final class ServiceDeletionScopeTests: XCTestCase {
    private let me = String(repeating: "a", count: 64)
    private let genPubkey = String(repeating: "b", count: 64)
    private let counterpart = String(repeating: "c", count: 64)

    private func scope(_ tags: [String]) -> ServiceDeletionScope {
        ServiceDeletionScope(pubkeyTags: tags, myPubkey: me) { [genPubkey] in
            $0 == genPubkey ? "group-1" : nil
        }
    }

    func testAddressedToMeOnlyCoversDirectMessages() {
        let scope = scope([me])
        XCTAssertTrue(scope.contains(chatId: counterpart, chatType: .dm))
        XCTAssertFalse(scope.contains(chatId: "group-1", chatType: .group))
        XCTAssertFalse(scope.contains(chatId: "channel-1", chatType: .channel))
    }

    func testAddressedToGroupGenKeyOnlyCoversThatGroup() {
        let scope = scope([genPubkey])
        XCTAssertTrue(scope.contains(chatId: "group-1", chatType: .group))
        XCTAssertFalse(scope.contains(chatId: "group-2", chatType: .group))
        XCTAssertFalse(scope.contains(chatId: counterpart, chatType: .dm))
    }

    func testAddressedToChannelOnlyCoversThatChannel() {
        let scope = scope(["channel-1"])
        XCTAssertTrue(scope.contains(chatId: "channel-1", chatType: .channel))
        XCTAssertFalse(scope.contains(chatId: "channel-2", chatType: .channel))
        XCTAssertFalse(scope.contains(chatId: counterpart, chatType: .dm))
    }

    func testAddressedToCounterpartCoversThatDirectChat() {
        let scope = scope([counterpart, me])
        XCTAssertTrue(scope.contains(chatId: counterpart, chatType: .dm))
        XCTAssertFalse(scope.contains(chatId: "group-1", chatType: .group))
    }

    func testNoPubkeyTagCoversNothing() {
        let scope = scope([])
        XCTAssertFalse(scope.contains(chatId: counterpart, chatType: .dm))
        XCTAssertFalse(scope.contains(chatId: "group-1", chatType: .group))
    }
}
