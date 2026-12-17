//
//  SettingsEntity.swift
//  MOSS
//

import Foundation
import MossKit
import WCDBSwift

/// Miscellaneous settings content.

public final class SettingsEntity: TableCodable {
    public let name: String
    public var value: String?

    public enum CodingKeys: String, CodingTableKey {
        // swiftlint:disable:next nesting
        public typealias Root = SettingsEntity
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
