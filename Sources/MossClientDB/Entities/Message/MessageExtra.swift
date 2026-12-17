//
//  MessageExtra.swift
//  MOSS
//

import WCDBSwift
import MossKit

/// Extra Message data; local only, not included in the Event.
public struct MessageExtra: Codable, ColumnJSONCodable {
    public var media: MessageMediaExtra?
    /// Whether the corresponding audio has been played.
    /// false means it has not been played yet; any other value, including nil, means it has been played.
    public var isPlayed: Bool?

    /// S (Start) marks the earliest event of a query, the one with the smallest createdAt.
    /// E (End) marks the latest event of a query, the one with the largest createdAt.
    /// Mapping: S -> 2, E -> 1.
    public var fetchFlag: EventDenseFetchFlag?

    /// Event completeness, used to notify about event insertion into the database.
    public var eventIntegrity: Bool? = true

    /// ttl of the burn-after-read message.
    public var barTTL: Int?
    /// Records which state a burn-after-read enable/disable notification belongs to.
    public var barNotificationState: DisappearingTagValue?

    /// Records information about the message being edited.
    public var reeditData: Data?  // Codable MessageReeditData
    public var recalledAt: Int64?

    /// Whether the message was sent by the server; true if the original pubkey is the server's public key.
    public var isFromService: Bool?
    /// Original server public key.
    public var originalPubkey: String?

    public init(
        media: MessageMediaExtra? = nil,
        isPlayed: Bool? = nil,
        fetchFlag: EventDenseFetchFlag? = nil,
        eventIntegrity: Bool? = true,
        barTTL: Int? = nil,
        barNotificationState: DisappearingTagValue? = nil,
        reeditData: Data? = nil,
        recalledAt: Int64? = nil,
        isFromService: Bool? = nil,
        originalPubkey: String? = nil
    ) {
        self.media = media
        self.isPlayed = isPlayed
        self.fetchFlag = fetchFlag
        self.eventIntegrity = eventIntegrity
        self.barTTL = barTTL
        self.barNotificationState = barNotificationState
        self.reeditData = reeditData
        self.recalledAt = recalledAt
        self.isFromService = isFromService
        self.originalPubkey = originalPubkey
    }

    /// Merges two MessageExtra values.
    public func merge(_ from: MessageExtra?) -> MessageExtra {
        guard let from else {
            return self
        }
        return MessageExtra(
            media: from.media ?? media,
            isPlayed: from.isPlayed ?? isPlayed,
            fetchFlag: from.fetchFlag ?? fetchFlag,
            eventIntegrity: from.eventIntegrity ?? eventIntegrity,
            barTTL: from.barTTL ?? barTTL,
            barNotificationState: from.barNotificationState ?? barNotificationState,
            reeditData: from.reeditData ?? reeditData,
            recalledAt: from.recalledAt ?? recalledAt,
            isFromService: from.isFromService ?? isFromService,
            originalPubkey: from.originalPubkey ?? originalPubkey
        )
    }
}
