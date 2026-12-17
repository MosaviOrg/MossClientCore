//
//  DatabaseConstants+BurnAfterRead.swift
//  MOSS
//

import Foundation
import MossKit

/// Timer selection type for burn-after-read settings.
public enum BurnAfterReadType: Int, Codable {
    case custom = 0  // Custom duration
    case preset = 1  // Preset duration
}

/// Content of the burn-after-read ttl event.
public struct BurnAfterReadTTLContent: Codable {
    /// Burn-after-read type.
    public var type: BurnAfterReadType
    /// Custom duration, in seconds.
    public var ttl: Int

    public init(type: BurnAfterReadType, ttl: Int) {
        self.type = type
        self.ttl = ttl
    }
}

public enum DisappearingTagValue: String, Codable {
    case open  // Burn-after-read enabled
    case close  // Burn-after-read disabled
}
