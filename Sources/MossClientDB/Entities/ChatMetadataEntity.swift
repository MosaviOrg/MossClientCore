//
//  ChatMetadataEntity.swift
//  MOSS
//

import Foundation
import MossKit
import WCDBSwift
import MossNostrKit

/// Extension data related to a chat.
public final class ChatMetadataEntity: TableCodable {
    /// Chat ID, same as ChatEntity.id.
    public let id: String

    // Burn after read
    /// Event id of the burn-after-read settings event.
    public var barEventId: String?
    /// Burn-after-read timer selection type. 0: custom duration, 1: preset duration.
    public var _barType: Int?
    /// Burn-after-read duration, in seconds.
    public var barTTL: Int?
    /// created_at of the burn-after-read settings event.
    public var barCreatedAt: Int64?

    public enum CodingKeys: String, CodingTableKey {
        // swiftlint:disable:next nesting
        public typealias Root = ChatMetadataEntity
        public static let objectRelationalMapping = TableBinding(CodingKeys.self) {
            BindColumnConstraint(id, isPrimary: true)
        }

        case id
        case barEventId = "bar_event_id"
        case _barType = "bar_type"
        case barTTL = "bar_ttl"
        case barCreatedAt = "bar_created_at"
    }

    public init(
        id: String,
        barEventId: String? = nil,
        barType: BurnAfterReadType? = nil,
        barTTL: Int? = nil,
        barCreatedAt: Int64? = nil
    ) {
        self.id = id
        self.barEventId = barEventId
        self._barType = barType?.rawValue
        self.barTTL = barTTL
        self.barCreatedAt = barCreatedAt
    }

    public init(
        chatId: String,
        event: NostrEvent,
        content: BurnAfterReadTTLContent
    ) {
        self.id = chatId
        self.barEventId = event.id
        self._barType = content.type.rawValue
        self.barTTL = content.ttl
        self.barCreatedAt = event.createdAt
    }
}

extension ChatMetadataEntity {
    public var barType: BurnAfterReadType? {
        guard let _barType else { return nil }
        return BurnAfterReadType(rawValue: _barType)
    }
}

extension ChatMetadataEntity: CustomStringConvertible {
    public var description: String {
        var result = "ChatMetadataEntity: \n"
        result += "id: \(id)\n"
        return result
    }
}
