//
//  UserMetadataFTSEntity.swift
//  MOSS
//

import Foundation
import MossKit
import WCDBSwift

/// Full-text search virtual table for user names.
public final class UserNameFTSEntity: TableCodable {
    public let pubkey: String
    public var name: String?
    public var displayName: String?
    public var alias: String?
    public var remark: String?

    public enum CodingKeys: String, CodingTableKey {
        // swiftlint:disable:next nesting
        public typealias Root = UserNameFTSEntity
        public static let objectRelationalMapping = TableBinding(CodingKeys.self) {
            BindVirtualTable(
                // Set the FTS version
                withModule: .FTS5,
                // Set the tokenizer
                and: BuiltinTokenizer.Verbatim
            )
            // Exclude columns from the FTS index
            BindColumnConstraint(pubkey, isNotIndexed: true)
        }

        case pubkey
        case name
        case displayName = "display_name"
        case alias
        case remark
    }

    public init(
        pubkey: String,
        name: String? = nil,
        displayName: String? = nil,
        alias: String? = nil,
        about: String? = nil,
        remark: String? = nil
    ) {
        self.pubkey = pubkey
        self.name = name
        self.displayName = displayName
        self.alias = alias
        self.remark = remark
    }
}

extension UserNameFTSEntity: CustomStringConvertible {
    public var description: String {
        var result = "UserNameFTSEntity: \n"
        result += "pubkey: \(pubkey)\n"
        result += "name: \(name ?? "")\n"
        result += "displayName: \(displayName ?? "")\n"
        result += "alias: \(alias ?? "")\n"
        return result
    }
}
