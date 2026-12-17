//
//  DbSamle.swift
//  MOSS
//

import Foundation
import MossKit
import WCDBSwift

public var userDatabaseHelper: UserDatabaseHelper {
    UserDatabaseHelper.shared
}

/// User database helper; uses the pubkey as the directory and database.db as the database name.

public class UserDatabaseHelper {
    public static let shared = UserDatabaseHelper()

    private struct State {
        var database: Database?
        var pubkey: String?
        var databasePath: String?
        var databaseFolder: String?
    }

    private let stateLock = NSLock()
    private var state = State()

    /// Database tables  [table name: table schema]
    private let models: [String: any TableCodable.Type] = [
        DatabaseTableName.userMetadata: UserMetadataEntity.self,
        DatabaseTableName.contact: ContactEntity.self,
        DatabaseTableName.settings: SettingsEntity.self,
        DatabaseTableName.contactRelationship: ContactRelationshipEntity.self,
        DatabaseTableName.message: MessageEntity.self,
        DatabaseTableName.chat: ChatEntity.self,
        DatabaseTableName.createdAtVerifier: CreatedAtVerifierEntity.self,
        DatabaseTableName.messageHistoryRecord: MessageHistoryRecordEntity.self,
        DatabaseTableName.deletedEvent: DeletedEventEntity.self,
        DatabaseTableName.pendingRecall: PendingRecallEntity.self,
        DatabaseTableName.groupMetadata: GroupMetadataEntity.self,
        DatabaseTableName.groupMember: GroupMemberEntity.self,
        DatabaseTableName.channelMetadata: ChannelMetadataEntity.self,
        DatabaseTableName.channelMember: ChannelMemberEntity.self,
        DatabaseTableName.groupKey: GroupKeyEntity.self,
        DatabaseTableName.groupApply: GroupApplyEntity.self,
        DatabaseTableName.giftWrapRecord: GiftWrapRecordEntity.self,
        DatabaseTableName.serverMetadata: ServerMetadataEntity.self,
        DatabaseTableName.chatMetadata: ChatMetadataEntity.self,
        DatabaseTableName.tasks: TasksEntity.self,
        DatabaseTableName.squarePost: PostEntity.self,
        DatabaseTableName.userPost: PostEntity.self,
        DatabaseTableName.localPost: LocalPostEntity.self,
        DatabaseTableName.postReply: PostReplyEntity.self,
        DatabaseTableName.momentsPrivacy: MomentsPrivacyEntity.self,
        DatabaseTableName.postLikes: PostLikesEntity.self,
        DatabaseTableName.momentsInteraction: MomentsInteractionEntity.self
    ]

    /// Virtual tables  [table name: table schema]
    private let virtualModels: [String: any TableCodable.Type] = [
        DatabaseVirtualTableName.messageFTS: MessageFTSEntity.self,
        DatabaseVirtualTableName.userNameFTS: UserNameFTSEntity.self,
        DatabaseVirtualTableName.groupMemberFTS: GroupMemberFTSEntity.self,
        DatabaseVirtualTableName.groupNameFTS: GroupNameFTSEntity.self,
        DatabaseVirtualTableName.channelNameFTS: ChannelNameFTSEntity.self,
        DatabaseVirtualTableName.serverNameFTS: ServerNameFTSEntity.self
    ]

    public var database: Database? {
        withStateLock { state.database }
    }

    public var pubkey: String? {
        withStateLock { state.pubkey }
    }

    public var databasePath: String? {
        withStateLock { state.databasePath }
    }

    public var databaseFolder: String? {
        withStateLock { state.databaseFolder }
    }

    public static var databaseRootFolder: String {
        return FileManager.default.documentDirectory + "/wcdb"
    }

    private init() {}

    public func clear() {
        withStateLock {
            state = State()
        }
    }

    /// Initializes the user database at `Documents/wcdb/<pubkey>/database.db`.
    ///
    /// Failure never falls back to a plaintext database: `database` stays `nil`
    /// and the error is reported through ``DatabaseEnvironment/capture(_:)``.
    /// Use ``open(pubkey:privateKey:)`` to handle the failure directly.
    /// - Parameters:
    ///   - pubkey: The current user's public key, used to isolate the database directory.
    ///   - privateKey: The current user's private key (hex), used to derive the database encryption key (WCDB Cipher).
    public func initialize(pubkey: String, privateKey: String) {
        do {
            try open(pubkey: pubkey, privateKey: privateKey)
        } catch {
            DBELog("UserDatabaseHelper initialize failed for pubkey \(pubkey): \(error)")
            DatabaseEnvironment.capture(error)
        }
    }

    /// Opens the user database at `Documents/wcdb/<pubkey>/database.db`.
    ///
    /// When ``DatabaseEnvironment/shouldEnableCipher`` is enabled, the database key
    /// is derived from the private key with ``AccountDatabaseCipher/deriveKey(privateKey:pubkey:)``.
    /// Opening is fail-closed: if SQLCipher is unavailable, the derived key cannot
    /// open an existing database, or the file is still plaintext, this throws instead
    /// of falling back to plaintext. Existing files are never deleted. On failure the
    /// current database state is cleared, so the call can be retried.
    /// - Parameters:
    ///   - pubkey: The current user's public key, used to isolate the database directory.
    ///   - privateKey: The current user's private key (hex), used to derive the database encryption key (WCDB Cipher).
    /// - Throws: ``AccountDatabaseCipher/CipherError``
    public func open(pubkey: String, privateKey: String) throws {
        let databaseFolder = UserDatabaseHelper.databaseRootFolder + "/" + pubkey
        let databasePath = databaseFolder + "/database.db"
        ensureDatabaseFolderExists(at: databaseFolder)
        let database: Database
        do {
            database = try Self.openDatabase(
                atPath: databasePath,
                pubkey: pubkey,
                privateKey: privateKey,
                cipherEnabled: shouldEnableDatabaseCipherForCurrentTarget()
            )
        } catch {
            clear()
            throw error
        }
        // Register the tokenizer.
        database.add(tokenizer: BuiltinTokenizer.Verbatim)
        updateState(database: database, pubkey: pubkey, databasePath: databasePath, databaseFolder: databaseFolder)
        DBILog("UserDatabaseHelper initialize: \(pubkey)")
        DBILog("UserDatabaseHelper initialize: \(databasePath)")
        // Global monitoring.
        // self.database?.trace(ofPerformance: { (_, _, _, sql, info) in
        //     DBILog("Takes \(info.costInNanoseconds) nanoseconds to execute sql \(sql)")
        // })
        configureDatabaseErrorTracing(database)
    }

    /// Iterates over Tables to create tables.
    public func createTables() {
        guard let db = database else {
            DBELog("Database is nil")
            DatabaseEnvironment.capture(DatabaseOprError.databaseIsNil)
#if DEBUG
            fatalError("Database is nil")
#else
            return
#endif
        }
        DBILog("Create tables")
        do {
            // Creating the same table from multiple threads causes an error.
            // https://github.com/Tencent/wcdb/issues/1116
            try db.run(transaction: { [weak self] _ in
                // Create tables within a transaction.
                guard let self else { return }
                // Create regular tables.
                for (tableName, tableType) in self.models {
                    try db.create(table: tableName, of: tableType)
                }

                // Create virtual tables for full-text search.
                for (tableName, tableType) in self.virtualModels {
                    try db.create(virtualTable: tableName, of: tableType)
                }
            })
        } catch {
            DBELog("Create tables error: \(error)")
        }
    }
}

private extension UserDatabaseHelper {

    func withStateLock<T>(_ block: () -> T) -> T {
        stateLock.lock()
        defer { stateLock.unlock() }
        return block()
    }

    func updateState(database: Database, pubkey: String, databasePath: String, databaseFolder: String) {
        withStateLock {
            state = State(
                database: database,
                pubkey: pubkey,
                databasePath: databasePath,
                databaseFolder: databaseFolder
            )
        }
    }

    func configureDatabaseErrorTracing(_ database: Database) {
        database.traceError { [weak self] (error: WCDBError) in
            self?.logDatabaseTraceError(error)
        }
    }

    func logDatabaseTraceError(_ error: WCDBError) {
        let message = "Database level: \(error.level), code: \(error.code), exCode: \(String(describing: error.extendedCode)), sql: \(error.sql ?? ""), msg: \(error.message ?? "")"
        switch error.level {
        case .Ignore, .Debug:
            DBDLog(message)
        case .Notice, .Warning:
            DBILog(message)
        case .Error, .Fatal:
            DBELog(message)
        }
    }

    func ensureDatabaseFolderExists(at path: String) {
        let fileManager = FileManager.default
        guard !fileManager.fileExists(atPath: path) else { return }
        do {
            try fileManager.createDirectory(atPath: path, withIntermediateDirectories: true, attributes: nil)
        } catch {
            DBELog("Failed to create database folder: \(error)")
        }
    }

    func shouldEnableDatabaseCipherForCurrentTarget() -> Bool {
        DatabaseEnvironment.shouldEnableCipher
    }
}

extension UserDatabaseHelper {

    /// Opens and verifies the database at `databasePath` without touching shared state.
    ///
    /// - Cipher disabled: opens as plaintext (only for hosts that explicitly turn
    ///   encryption off, such as test targets).
    /// - Cipher enabled: confirms SQLCipher is linked, opens with the derived key,
    ///   reads the schema, and confirms the file header is not plaintext. Any failure
    ///   throws; nothing falls back to plaintext.
    /// On failure, files created by this call for a new database are removed;
    /// an existing database file is never deleted.
    static func openDatabase(
        atPath databasePath: String,
        pubkey: String,
        privateKey: String,
        cipherEnabled: Bool
    ) throws -> Database {
        let database = Database(at: databasePath)
        guard cipherEnabled else {
            DBILog("Skip database cipher")
            return database
        }
        let hasExistingDatabase = FileManager.default.fileExists(atPath: databasePath)
        do {
            let cipherKey = try AccountDatabaseCipher.deriveKey(privateKey: privateKey, pubkey: pubkey)
            AccountDatabaseCipher.apply(cipherKey, to: database)
            // WCDB reads the first page while opening a handle, so with a wrong key
            // even `PRAGMA cipher_version` fails. Treat a failed query as `cannotOpen`
            // and only an empty result as `cipherUnavailable`.
            let cipherAvailable: Bool
            do {
                cipherAvailable = try AccountDatabaseCipher.isCipherAvailable(on: database)
            } catch {
                throw AccountDatabaseCipher.CipherError.cannotOpen
            }
            guard cipherAvailable else {
                throw AccountDatabaseCipher.CipherError.cipherUnavailable
            }
            do {
                // Read the schema to confirm the key actually decrypts the pages.
                _ = try database.getValue(
                    from: StatementSelect().select(Column.all().count()).from("sqlite_master")
                )
            } catch {
                throw AccountDatabaseCipher.CipherError.cannotOpen
            }
            guard !AccountDatabaseCipher.hasPlaintextHeader(atPath: databasePath) else {
                throw AccountDatabaseCipher.CipherError.databaseNotEncrypted
            }
            DBILog("Database cipher enabled for pubkey: \(pubkey)")
            return database
        } catch {
            database.close()
            if !hasExistingDatabase {
                try? database.removeFiles()
            }
            DBELog("Failed to open encrypted database \(databasePath): \(error)")
            throw error
        }
    }

    /// Runs a database transaction.
    /// - Parameter transaction: The transaction closure.
    /// - Throws: An error if the database is not initialized or the transaction fails.
    public static func run(
        transaction: @escaping WCDBSwift.TransactionInterface.TransactionClosure
    ) throws {
        guard let db = userDatabaseHelper.database else {
            DBELog("Database is nil, cannot run transaction")
            throw DatabaseOprError.databaseIsNil
        }
        try db.run(transaction: transaction)
    }

    /// Deletes the user database.
    /// - Parameter pubkey: The user's public key.
    public static func deleteUserDatabase(pubkey: String) {
        let databaseFolder = UserDatabaseHelper.databaseRootFolder + "/" + pubkey
        let fileManager = FileManager.default
        do {
            if fileManager.fileExists(atPath: databaseFolder) {
                try fileManager.removeItem(atPath: databaseFolder)
                DBILog("Successfully deleted user database at: \(databaseFolder)")
            }
        } catch {
            DBELog("Failed to delete user database: \(error)")
        }
    }

    /// Deletes all user databases.
    public static func deleteAllUserDatabases() {
        let databaseRootFolder = UserDatabaseHelper.databaseRootFolder
        let fileManager = FileManager.default
        do {
            if fileManager.fileExists(atPath: databaseRootFolder) {
                try fileManager.removeItem(atPath: databaseRootFolder)
                DBILog("Successfully deleted all user databases at: \(databaseRootFolder)")
            }
        } catch {
            DBELog("Failed to delete all user databases: \(error)")
        }
    }
}
