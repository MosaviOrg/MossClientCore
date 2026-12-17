//
//  ServerMetadataEntity.swift
//  MOSS
//

import Foundation
import MossKit
import WCDBSwift

/// Service account metadata, including team accounts.
public final class ServerMetadataEntity: TableCodable {
    public let id: String
    public var lang: String
    public var name: String
    public var avatarURL: URL?
    /// `ServerMetadataType` type.
    private var _type: Int
    public var desc: String?
    public var nameColor: String?
    public var createdAt: Int64?
    public var updatedAt: Int64?

    public enum CodingKeys: String, CodingTableKey {
        // swiftlint:disable:next nesting
        public typealias Root = ServerMetadataEntity
        case id
        case lang
        case name
        case _type = "type"
        case avatarURL = "avatar_url"
        case desc = "description"
        case nameColor = "name_color"
        case createdAt = "created_at"
        case updatedAt = "updated_at"

        public static let objectRelationalMapping = TableBinding(CodingKeys.self) {
            /// Composite primary key
            BindMultiPrimary(id, lang)
        }
    }

    public init(
        id: String,
        lang: String,
        name: String,
        type: Int,
        avatarURL: URL? = nil,
        desc: String? = nil,
        nameColor: String? = nil,
        createdAt: Int64? = nil,
        updatedAt: Int64? = nil
    ) {
        self.id = id
        self.lang = lang
        self.name = name
        self.avatarURL = avatarURL
        self._type = type
        self.desc = desc
        self.nameColor = nameColor
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }
}

extension ServerMetadataEntity {
    public var type: ServerMetadataType {
        get {
            ServerMetadataType(rawValue: _type) ?? .team
        }
        set {
            _type = newValue.rawValue
        }
    }
}

extension ServerMetadataEntity: CustomStringConvertible {
    public var description: String {
        """
        ServerMetadataEntity:
        id: \(id)
        lang: \(lang)
        name: \(name)
        type: \(type)
        """
    }
}
