//
//  GiftWrapRecordEntity.swift
//  MOSS
//

import Foundation
import MossKit
import WCDBSwift

/// Records the rumor id and signing private key for a gift wrap.
public final class GiftWrapRecordEntity: TableCodable {
    public var rumorId: String
    public var giftWrapId: String
    public var wrapperPrivateKey: String
    /// The signer (one-time key) of a received gift wrap.
    /// Group recalls are signed with this one-time key, so it identifies the sender of the message.
    /// Not set for messages sent from this device; derive it from wrapperPrivateKey instead.
    public var wrapperPubkey: String?

    public enum CodingKeys: String, CodingTableKey {
        // swiftlint:disable:next nesting
        public typealias Root = GiftWrapRecordEntity
        case rumorId = "rumor_id"
        case giftWrapId = "gift_wrap_id"
        case wrapperPrivateKey = "wrapper_private_key"
        case wrapperPubkey = "wrapper_pubkey"

        public static let objectRelationalMapping = TableBinding(CodingKeys.self) {
            BindColumnConstraint(rumorId, isPrimary: true)
            BindColumnConstraint(giftWrapId, isNotNull: true, defaultTo: "")
            BindColumnConstraint(wrapperPrivateKey, isNotNull: true, defaultTo: "")
        }
    }

    public init(rumorId: String, giftWrapId: String, wrapperPrivateKey: String, wrapperPubkey: String? = nil) {
        self.rumorId = rumorId
        self.giftWrapId = giftWrapId
        self.wrapperPrivateKey = wrapperPrivateKey
        self.wrapperPubkey = wrapperPubkey
    }
}

extension GiftWrapRecordEntity: CustomStringConvertible {
    public var description: String {
        """
        GiftWrapRecordEntity:
        rumorId: \(rumorId)
        giftWrapId: \(giftWrapId)
        wrapperPrivateKey: \(wrapperPrivateKey)
        """
    }
}
