//
//  ChannelNameFTSEntity.swift
//  MOSS
//

import Foundation
import MossKit
import WCDBSwift

public final class ChannelNameFTSEntity: TableCodable {
    /// Channel ID.
    public let id: String
    public var name: String?
    public var remark: String?

    public enum CodingKeys: String, CodingTableKey {
        // swiftlint:disable:next nesting
        public typealias Root = ChannelNameFTSEntity
        public static let objectRelationalMapping = TableBinding(CodingKeys.self) {
            BindVirtualTable(
                withModule: .FTS5,
                and: BuiltinTokenizer.Verbatim
            )
            BindColumnConstraint(id, isNotIndexed: true)
        }

        case id
        case name
        case remark
    }

    public init(
        id: String,
        name: String? = nil,
        remark: String? = nil
    ) {
        self.id = id
        self.name = name
        self.remark = remark
    }
}

extension ChannelNameFTSEntity: CustomStringConvertible {
    public var description: String {
        var result = "ChannelNameFTSEntity: \n"
        result += "id: \(id)\n"
        result += "name: \(name ?? "")\n"
        result += "remark: \(remark ?? "")\n"
        return result
    }
}
