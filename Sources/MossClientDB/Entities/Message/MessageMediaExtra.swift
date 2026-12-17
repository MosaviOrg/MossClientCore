//
//  MessageMediaExtra.swift
//  MOSS
//

import WCDBSwift
import MossKit

public struct MessageMediaExtra: Codable, ColumnJSONCodable {
    /// Whether compression has finished.
    public var isCompressed: Bool
    /// Whether the upload succeeded.
    public var isUploaded: Bool
    /// Path of the local resource relative to the home directory, without file://; use FileManager.getAbsolutePath() to get the absolute path.
    public var localPath: String
    /// Photo library ID of the media resource.
    public var localIdentifier: String?

    public enum CodingKeys: String, CodingKey {
        case isCompressed
        case isUploaded
        case localPath
        case localIdentifier
    }

    public init(
        isCompressed: Bool,
        isUploaded: Bool,
        localPath: String,
        localIdentifier: String? = nil
    ) {
        self.isCompressed = isCompressed
        self.isUploaded = isUploaded
        self.localPath = localPath
        self.localIdentifier = localIdentifier
    }
}
