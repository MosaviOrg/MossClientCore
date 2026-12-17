//
//  MomentsPrivacyEntity.swift
//  MOSS
//

import WCDBSwift
import MossKit

public final class MomentsPrivacyEntity: TableCodable {
    public let pubkey: String
    public var backgroundURL: URL?

    public enum CodingKeys: String, CodingTableKey {
        // swiftlint:disable:next nesting
        public typealias Root = MomentsPrivacyEntity
        case pubkey
        case backgroundURL = "background_url"

        public static let objectRelationalMapping = TableBinding(CodingKeys.self) {
            BindColumnConstraint(pubkey, isPrimary: true)
        }
    }

    public init(pubkey: String, backgroundURL: URL?) {
        self.pubkey = pubkey
        self.backgroundURL = backgroundURL
    }
}
