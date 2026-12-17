//
//  GroupApplyEntity.swift
//  MOSS
//

import Foundation
import MossKit
import WCDBSwift

/// Group join applicant list.
public final class GroupApplyEntity: TableCodable {
    /// Group id.
    public let id: String
    /// Applicant pubkey.
    public let pubkey: String
    /// Application time.
    public var createdAt: Int64

    public enum CodingKeys: String, CodingTableKey {
        // swiftlint:disable:next nesting
        public typealias Root = GroupApplyEntity
        case id, pubkey
        case createdAt = "created_at"

        public static let objectRelationalMapping = TableBinding(CodingKeys.self) {
            /// Composite primary key.
            BindMultiPrimary(id, pubkey)
        }
    }

    public init(
        id: String,
        pubkey: String,
        createdAt: Int64
    ) {
        self.id = id
        self.pubkey = pubkey
        self.createdAt = createdAt
    }
}

extension GroupApplyEntity: CustomStringConvertible {
    public var description: String {
        """
        GroupApplyEntity:
        id: \(id)
        pubkey: \(pubkey)
        createdAt: \(createdAt)
        """
    }
}
