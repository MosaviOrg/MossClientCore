//
//  BaseOperator.swift
//  MOSS
//

import Foundation
import MossKit
import WCDBSwift

public class BaseOperator {
    public var database: Database {
        get throws {
            guard let database = userDatabaseHelper.database else {
                DBELog("Database is nil")
#if DEBUG
                DatabaseEnvironment.capture(DatabaseOprError.databaseIsNil)
                fatalError("Database is nil")
#else
                throw DatabaseOprError.databaseIsNil
#endif
            }
            return database
        }
    }

    public var myPubkey: String {
        guard let pubkey = userDatabaseHelper.pubkey else {
            DBELog("Database myPubkey is nil")
#if DEBUG
            DatabaseEnvironment.capture(DatabaseOprError.pubkeyIsNil)
            fatalError("Database Pubkey is nil")
#else
            return ""
#endif
        }
        return pubkey
    }

    /// Delay notifications by at least 1 second to avoid frequent UI refreshes during batch data updates.
    public let debouncer = Debouncer(interval: 1)

    public var rowidColumn: Column {
        Column(named: "rowid")
    }
}
