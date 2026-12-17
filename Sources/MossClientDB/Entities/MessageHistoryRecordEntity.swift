//
//  MessageHistoryRecord.swift
//  MOSS
//

import Foundation
import MossKit
import WCDBSwift

/// On a user's first login, a portion of the message history is fetched.
/// This records which users or chat partners have already had their message history fetched.
public final class MessageHistoryRecordEntity: TableCodable {
    public let name: String

    public enum CodingKeys: String, CodingTableKey {
        // swiftlint:disable:next nesting
        public typealias Root = MessageHistoryRecordEntity
        case name
        public static let objectRelationalMapping = TableBinding(CodingKeys.self) {
            BindColumnConstraint(name, isPrimary: true)
        }
    }

    public init(name: String) {
        self.name = name
    }
}
