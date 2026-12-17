//
//  ChannelMemberEntity.swift
//  MOSS
//

import Foundation
import MossKit
import WCDBSwift

/// Channel member.
public final class ChannelMemberEntity: TableCodable {
    /// Channel ID.
    public let id: String
    /// Member pubkey.
    public let pubkey: String
    /// Member role.
    public var _role: String?
    /// Member alias.
    public var alias: String?
    /// Whether the member is hidden.
    public var isHidden: Bool

    public enum CodingKeys: String, CodingTableKey {
        // swiftlint:disable:next nesting
        public typealias Root = ChannelMemberEntity
        case id, pubkey
        case _role = "role"
        case alias
        case isHidden = "is_hidden"

        public static let objectRelationalMapping = TableBinding(CodingKeys.self) {
            /// Composite primary key.
            BindMultiPrimary(id, pubkey)
            BindIndex(id, namedWith: "_channel_member_id_index")
            BindColumnConstraint(_role, isNotNull: true, defaultTo: "0")
            BindIndex(_role, namedWith: "_channel_member_role_index")
            BindColumnConstraint(isHidden, isNotNull: true, defaultTo: false)
        }
    }

    public init(
        id: String,
        pubkey: String,
        role: ChannelMemberRole? = nil,
        alias: String? = nil,
        isHidden: Bool = false
    ) {
        self.id = id
        self.pubkey = pubkey
        self._role = role?.rawValue ?? ChannelMemberRole.member.rawValue
        self.alias = alias
        self.isHidden = isHidden
    }
}

extension ChannelMemberEntity {
    /// Member role.
    public var role: ChannelMemberRole {
        get {
            guard let _role else {
                return .member
            }
            return ChannelMemberRole(rawValue: _role) ?? .member
        }
        set {
            _role = newValue.rawValue
        }
    }
}

extension ChannelMemberEntity: CustomStringConvertible {
    public var description: String {
        """
        ChannelMemberEntity:
            id: \(id)
            pubkey: \(pubkey)
            alias: \(alias ?? "nil")
            role: \(_role ?? "0")
            isHidden: \(isHidden)
        """
    }
}
