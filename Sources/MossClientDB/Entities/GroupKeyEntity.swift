//
//  GroupKeyEntity.swift
//  MOSS
//

import Foundation
import MossKit
import WCDBSwift

public final class GroupKeyEntity: TableCodable {
    // Group id
    public let id: String
    public let pubkey: String
    public let privkey: String
    /// genkey version number.
    public var ver: Int
    /// Timestamp when the data was stored.
    public var insertedAt: Int

    public enum CodingKeys: String, CodingTableKey {
        // swiftlint:disable:next nesting
        public typealias Root = GroupKeyEntity
        case id, pubkey, privkey
        case ver
        case insertedAt = "inserted_at"

        public static let objectRelationalMapping = TableBinding(CodingKeys.self) {
            BindColumnConstraint(pubkey, isPrimary: true)
            BindColumnConstraint(ver, isNotNull: true, defaultTo: 0)
            BindColumnConstraint(insertedAt, isNotNull: true, defaultTo: 0)
            BindIndex(ver.asIndex(orderBy: .descending), namedWith: "_group_key_ver_index")
            BindIndex(id, ver.asIndex(orderBy: .descending), namedWith: "_group_key_id_ver_index")
            BindIndex(insertedAt.asIndex(orderBy: .descending), namedWith: "_group_key_insertedAt_index")
        }
    }

    public init(
        id: String,
        pubkey: String,
        privkey: String,
        ver: Int = 0
    ) {
        self.id = id
        self.pubkey = pubkey
        self.privkey = privkey
        self.ver = ver
        self.insertedAt = Date().currentTimestamp
    }
}

extension GroupKeyEntity: CustomStringConvertible {
    public var description: String {
        """
        GroupKeyEntity:
        id: \(id)
        pubkey: \(pubkey)
        ver: \(ver)
        insertedAt: \(insertedAt)
        """
    }
}
