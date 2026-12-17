//
//  EventDenseFetchFlag.swift
//  MOSS
//

import Foundation
import MossKit

public enum EventDenseFetchFlag: Int, Codable {
    /// Marks the start of a fetch operation.
    case start = 2

    /// Marks the end of a fetch operation.
    case end = 1

    // Custom coding keys to match the raw values.
    public enum CodingKeys: String, CodingKey {
        case start
        case end
    }

    // Custom initializer that decodes from the raw value.
    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let rawValue = try container.decode(Int.self)
        switch rawValue {
        case 2:
            self = .start
        case 1:
            self = .end
        default:
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Invalid FetchFlag value")
        }
    }

    // Custom encoding method that encodes the data as the raw value.
    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(self.rawValue)
    }
}
