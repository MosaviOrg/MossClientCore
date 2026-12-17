//
//  ServerNameFTSEntity.swift
//  MOSS
//

import Foundation
import MossKit
import WCDBSwift

/// FTS entity for team/service account names.
public final class ServerNameFTSEntity: TableCodable {
    public let id: String
    public var lang: String
    public var name: String?

    public enum CodingKeys: String, CodingTableKey {
        // swiftlint:disable:next nesting
        public typealias Root = ServerNameFTSEntity
        public static let objectRelationalMapping = TableBinding(CodingKeys.self) {
            BindVirtualTable(
                withModule: .FTS5,
                and: BuiltinTokenizer.Verbatim
            )
            BindColumnConstraint(id, isNotIndexed: true)
            BindColumnConstraint(lang, isNotIndexed: true)
        }

        case id
        case lang
        case name
    }

    public init(
        id: String,
        lang: String,
        name: String? = nil
    ) {
        self.id = id
        self.lang = lang
        self.name = name
    }
}

extension ServerNameFTSEntity: CustomStringConvertible {
    public var description: String {
        var result = "ServerNameFTSEntity: \n"
        result += "id: \(id)\n"
        result += "lang: \(lang)\n"
        result += "name: \(name ?? "")\n"
        return result
    }
}
