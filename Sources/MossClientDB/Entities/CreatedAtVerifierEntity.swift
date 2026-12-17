//
//  CreatedAtVerifierEntity.swift
//  MOSS
//

import Foundation
import MossKit
import WCDBSwift

/// Records the created_at of each event unqiueID so that the client only uses the latest data.

public final class CreatedAtVerifierEntity: TableCodable {
    public let name: String
    public var value: String?

    public enum CodingKeys: String, CodingTableKey {
        // swiftlint:disable:next nesting
        public typealias Root = CreatedAtVerifierEntity
        case name
        case value
        public static let objectRelationalMapping = TableBinding(CodingKeys.self) {
            BindColumnConstraint(name, isPrimary: true)
        }
    }

    public init(name: String, value: String?) {
        self.name = name
        self.value = value
    }
}
