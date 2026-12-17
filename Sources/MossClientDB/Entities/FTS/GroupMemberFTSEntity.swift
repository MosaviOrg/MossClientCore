//
//  GroupMemberFTSEntity.swift
//  MOSS
//

import Foundation
import MossKit
import WCDBSwift

public final class GroupMemberFTSEntity: TableCodable {
    public let groupId: String
    public let pubkey: String

    /// The user's alias in the group.
    public var alias: String?

    public enum CodingKeys: String, CodingTableKey {
        // swiftlint:disable:next nesting
        public typealias Root = GroupMemberFTSEntity
        public static let objectRelationalMapping = TableBinding(CodingKeys.self) {
            BindVirtualTable(
                withModule: .FTS5,
                and: BuiltinTokenizer.Verbatim
            )
            BindColumnConstraint(groupId, isNotIndexed: true)
            BindColumnConstraint(pubkey, isNotIndexed: true)
        }

        case groupId = "group_id"
        case pubkey
        case alias
    }

    public init(
        groupId: String,
        pubkey: String,
        alias: String? = nil
    ) {
        self.groupId = groupId
        self.pubkey = pubkey
        self.alias = alias
    }
}

extension GroupMemberFTSEntity: CustomStringConvertible {
    public var description: String {
        var result = "GroupMemberFTSEntity: \n"
        result += "groupId: \(groupId)\n"
        result += "pubkey: \(pubkey)\n"
        result += "alias: \(alias ?? "")\n"
        return result
    }
}
