//
//  ContactEntity.swift
//  MOSS
//

import Foundation
import WCDBSwift
import MossKit

/// Contact.
public final class ContactEntity: TableCodable {
    public let pubkey: String

    public var type: ApplicationTypeName? {
        get {
            guard let _type else {
                return nil
            }
            return ApplicationTypeName(rawValue: _type) ?? ApplicationTypeName.moss
        }
        set {
            _type = newValue?.rawValue
        }
    }
    private var _type: String?

    /// Latin letter for the user name.
    /// Value range is `[A-Z/0-9]`; may be `nil`.
    public var nameLatin: String?

    public let updatedAt: Int64

    public enum CodingKeys: String, CodingTableKey {
        // swiftlint:disable:next nesting
        public typealias Root = ContactEntity
        case pubkey
        case _type = "type"
        case nameLatin = "name_latin"
        case updatedAt = "updated_at"
        public static let objectRelationalMapping = TableBinding(CodingKeys.self) {
            BindColumnConstraint(pubkey, isPrimary: true)
        }
    }

    public init(pubkey: String, type: ApplicationTypeName?, nameLatin: String?) {
        self.pubkey = pubkey
        self.updatedAt = Int64(Date().currentTimestamp)
        self.type = type
        self.nameLatin = nameLatin
    }
}

extension ContactEntity: CustomStringConvertible {
    public var description: String {
        var result = "ContactEntity: \n"
        result += "pubkey: \(pubkey)\n"
        result += "updatedAt: \(updatedAt)\n"
        return result
    }
}
