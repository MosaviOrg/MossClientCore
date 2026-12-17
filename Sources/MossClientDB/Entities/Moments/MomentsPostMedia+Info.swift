//
//  MomentsPostMediaItem+Info.swift
//  MOSS
//

import Foundation
import MossKit

extension MomentsPostMediaItem {
    public struct LocalInfo: Codable {
        public var localIdentifier: String
        /// Path of the local resource relative to the sandbox app directory. Use FileManager.getAbsolutePath() to get the absolute path.
        public var filePath: String

        public init(localIdentifier: String, filePath: String) {
            self.localIdentifier = localIdentifier
            self.filePath = filePath
        }
    }

    public struct ImageInfo: Codable {
        public var url: URL?
        public var thumbnail: URL?
        public var width: Int
        public var height: Int
        public var localInfo: LocalInfo?

        // swiftlint:disable:next nesting
        private enum CodingKeys: String, CodingKey { case url, thumbnail, width, height, localInfo }

        public init(url: URL? = nil, thumbnail: URL? = nil, width: Int, height: Int, localInfo: LocalInfo?) {
            self.url = url
            self.thumbnail = thumbnail
            self.width = width
            self.height = height
            self.localInfo = localInfo
        }

        public init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            if let s = try c.decodeIfPresent(String.self, forKey: .url) {
                self.url = URL(string: s)
            } else {
                self.url = nil
            }
            if let s = try c.decodeIfPresent(String.self, forKey: .thumbnail) {
                self.thumbnail = URL(string: s)
            } else {
                self.thumbnail = nil
            }
            self.width = try c.decodeIfPresent(Int.self, forKey: .width) ?? 0
            self.height = try c.decodeIfPresent(Int.self, forKey: .height) ?? 0
            self.localInfo = try c.decodeIfPresent(LocalInfo.self, forKey: .localInfo)
        }

        public func encode(to encoder: Encoder) throws {
            var c = encoder.container(keyedBy: CodingKeys.self)
            if let url {
                try c.encode(url.absoluteString, forKey: .url)
            }
            if let thumbnail {
                try c.encode(thumbnail.absoluteString, forKey: .thumbnail)
            }
            try c.encodeIfPresent(width, forKey: .width)
            try c.encodeIfPresent(height, forKey: .height)
            try c.encodeIfPresent(localInfo, forKey: .localInfo)
        }
    }

    public struct VideoInfo: Codable {
        public var url: URL?
        public var thumbnail: URL?
        public var cover: URL?
        public var width: Int
        public var height: Int
        public var duration: Int  // Duration in milliseconds
        public var localInfo: LocalInfo?

        // swiftlint:disable:next nesting
        private enum CodingKeys: String, CodingKey { case url, thumbnail, cover, width, height, duration, localInfo }

        public init(url: URL? = nil, thumbnail: URL? = nil, cover: URL? = nil, width: Int, height: Int, duration: Int, localInfo: LocalInfo?) {
            self.url = url
            self.thumbnail = thumbnail
            self.cover = cover
            self.width = width
            self.height = height
            self.duration = duration
            self.localInfo = localInfo
        }

        public init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)

            if let s = try c.decodeIfPresent(String.self, forKey: .url) {
                self.url = URL(string: s)
            } else {
                self.url = nil
            }

            if let s = try c.decodeIfPresent(String.self, forKey: .thumbnail) {
                self.thumbnail = URL(string: s)
            } else {
                self.thumbnail = nil
            }

            if let s = try c.decodeIfPresent(String.self, forKey: .cover) {
                self.cover = URL(string: s)
            } else {
                self.cover = nil
            }

            self.width = try c.decodeIfPresent(Int.self, forKey: .width) ?? 0
            self.height = try c.decodeIfPresent(Int.self, forKey: .height) ?? 0
            self.duration = try c.decodeIfPresent(Int.self, forKey: .duration) ?? 0
            self.localInfo = try c.decodeIfPresent(LocalInfo.self, forKey: .localInfo)
        }

        public func encode(to encoder: Encoder) throws {
            var c = encoder.container(keyedBy: CodingKeys.self)
            if let url {
                try c.encode(url.absoluteString, forKey: .url)
            }
            if let thumbnail {
                try c.encode(thumbnail.absoluteString, forKey: .thumbnail)
            }
            if let cover {
                try c.encode(cover.absoluteString, forKey: .cover)
            }
            try c.encodeIfPresent(width, forKey: .width)
            try c.encodeIfPresent(height, forKey: .height)
            try c.encodeIfPresent(duration, forKey: .duration)
            try c.encodeIfPresent(localInfo, forKey: .localInfo)
        }
    }

    /// Returns the local info identifier if present; otherwise returns `nil`.
    public var localIdentifier: String? {
        switch self {
        case .image(let imageInfo):
            return imageInfo.localInfo?.localIdentifier
        case .video(let videoInfo):
            return videoInfo.localInfo?.localIdentifier
        case .unknown:
            return nil
        }
    }
}
