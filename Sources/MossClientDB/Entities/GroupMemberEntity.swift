//
//  GroupMemberEntity.swift
//  MOSS
//

import Foundation
import MossKit
import WCDBSwift

/// Group member.
public final class GroupMemberEntity: TableCodable {
    /// Group ID.
    public let id: String
    /// Member pubkey.
    public let pubkey: String
    /// Member alias.
    public var alias: String?
    /// Member role.
    public var _role: String?

    /// Member sort index.
    public var orderIndex: Int
    /// Member info version number.
    public var memberVer: Int

    public enum CodingKeys: String, CodingTableKey {
        // swiftlint:disable:next nesting
        public typealias Root = GroupMemberEntity
        case id, pubkey, alias
        case _role = "role"
        case orderIndex = "order_index"
        case memberVer = "member_ver"

        public static let objectRelationalMapping = TableBinding(CodingKeys.self) {
            /// Composite primary key.
            BindMultiPrimary(id, pubkey)
            BindIndex(id, namedWith: "_group_member_id_index")
            BindColumnConstraint(_role, isNotNull: true, defaultTo: "0")
            BindColumnConstraint(orderIndex, isNotNull: true, defaultTo: 0)
            BindColumnConstraint(memberVer, isNotNull: true, defaultTo: 0)
            BindIndex(orderIndex.asIndex(orderBy: .ascending), namedWith: "_group_member_order_index_index")
        }
    }

    public init(
        id: String,
        pubkey: String,
        alias: String? = nil,
        role: GroupMemberRole? = nil,
        orderIndex: Int = 0,
        memberVer: Int = 0
    ) {
        self.id = id
        self.pubkey = pubkey
        self.alias = alias
        self._role = role?.rawValue ?? GroupMemberRole.member.rawValue
        self.orderIndex = orderIndex
        self.memberVer = memberVer
    }
}

extension GroupMemberEntity {
    /// Member role.
    public var role: GroupMemberRole {
        get {
            guard let _role else {
                return .member
            }
            return GroupMemberRole(rawValue: _role) ?? .member
        }
        set {
            _role = newValue.rawValue
        }
    }
}

extension GroupMemberEntity: CustomStringConvertible {
    public var description: String {
        """
        GroupMemberEntity:
            id: \(id)
            pubkey: \(pubkey)
            alias: \(alias ?? "nil")
            role: \(_role ?? "0")
            orderIndex: \(orderIndex)
            memberVer: \(memberVer)
        """
    }
}
