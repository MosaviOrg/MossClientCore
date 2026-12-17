//
//  MomentsPostMedia.swift
//  MOSS
//

import WCDBSwift
import MossKit

/// Source of posts in the Moments square.
public enum MomentsPostSource: Codable, Equatable, Hashable {
    case square         // Moments square
    case user(String)   // User profile page, string is user pubkey

    public var rawValue: String {
        switch self {
        case .square:
            return "square"
        case .user(let pubkey):
            return pubkey
        }
    }
}

/// Moments post media type.
public enum MomentsPostMediaType: Int, Codable {
    case image = 1
    case video = 2
}

/// Moments post media data.
public enum MomentsPostMediaItem: Codable, ColumnJSONCodable {
    case image(ImageInfo)
    case video(VideoInfo)
    // Compatibility with unknown types published by newer versions
    case unknown

    private enum CodingKeys: String, CodingKey {
        case type
        case content
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let type = try? container.decodeIfPresent(MomentsPostMediaType.self, forKey: .type)
        guard let type = type else {
            self = .unknown
            return
        }

        switch type {
        case .image:
            let data = try container.decode(Self.ImageInfo.self, forKey: .content)
            self = .image(data)
        case .video:
            let data = try container.decode(Self.VideoInfo.self, forKey: .content)
            self = .video(data)
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case .image(let data):
            try container.encode(MomentsPostMediaType.image, forKey: .type)
            try container.encode(data, forKey: .content)
        case .video(let data):
            try container.encode(MomentsPostMediaType.video, forKey: .type)
            try container.encode(data, forKey: .content)
        case .unknown:
            break  // No encoding for unknown type
        }
    }
}
