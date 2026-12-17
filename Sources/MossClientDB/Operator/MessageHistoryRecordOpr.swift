//
//  MessageHistoryRecordOpr.swift
//  MOSS
//

import Foundation
import MossKit

/// Message history record operations.
public class MessageHistoryRecordOpr: BaseOperator {

    public static let shared = MessageHistoryRecordOpr()

    public let currentTableName = DatabaseTableName.messageHistoryRecord

    public func upsert(name: String) throws {
        let object = MessageHistoryRecordEntity(name: name)
        try database.insertOrIgnore(object, intoTable: currentTableName)
    }
    public func list() -> [MessageHistoryRecordEntity] {
        let data: [MessageHistoryRecordEntity]? = try? database.getObjects(fromTable: currentTableName)
        return data ?? []
    }
}
