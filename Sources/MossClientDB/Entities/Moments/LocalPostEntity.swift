//
//  LocalPostEntity.swift
//  MOSS
//

import WCDBSwift
import MossKit

public final class LocalPostEntity: TableCodable {

    public static let LocalPostIDPrefix = "local_post_"
    public static var generateLocalPostID: String {
        return LocalPostIDPrefix + UUID().uuidString
    }

    public let localPostID: String
    public let pubkey: String
    public let createdAt: Int64
    public var content: String = ""
    public var mediaList: [MomentsPostMediaItem] = []

    public var parsedTexts: [ParsedText] = []

    /// Publishing state of a local post.
    /// * 0 - Initial state (queued, not started)
    /// * 1 - Compressing
    /// * 2 - Uploading
    /// * 3 - Publishing
    /// * 4 - Published successfully
    /// * 5 - Publishing failed
    public var status: Int = 0
    public var lastError: String?
    public var updatedAt: Int64 = 0

    public enum CodingKeys: String, CodingTableKey {
        // swiftlint:disable:next nesting
        public typealias Root = LocalPostEntity
        public static let objectRelationalMapping = TableBinding(CodingKeys.self) {
            BindColumnConstraint(localPostID, isPrimary: true)
            // Required, non-empty fields.
            BindColumnConstraint(pubkey, isNotNull: true)
            BindColumnConstraint(createdAt, isNotNull: true)

            // Provide default values so that a valid record is still produced when some fields are omitted on insert.
            BindColumnConstraint(content, defaultTo: "")
            BindColumnConstraint(mediaList, defaultTo: "[]")
            BindColumnConstraint(parsedTexts, defaultTo: "[]")
            BindColumnConstraint(status, defaultTo: 0)
            BindColumnConstraint(updatedAt, defaultTo: 0)

            BindIndex(createdAt, namedWith: "_idx_local_post_created_at")
            BindIndex(updatedAt, namedWith: "_idx_local_post_updated_at")
        }

        case localPostID = "local_post_id"
        case pubkey = "pubkey"
        case createdAt = "created_at"
        case content = "content"
        case mediaList = "media_list"
        case parsedTexts = "parsed_texts"
        case status = "status"
        case lastError = "last_error"
        case updatedAt = "updated_at"
    }

    public init(
        localPostID: String,
        pubkey: String,
        createdAt: Int64,
        content: String,
        mediaList: [MomentsPostMediaItem] = []
    ) {
        self.localPostID = localPostID
        self.pubkey = pubkey
        self.createdAt = createdAt
        self.content = content
        self.mediaList = mediaList
        self.parsedTexts = parseEventContent(content)
    }

    /// Updates attachment info based on the given item's localInfo localIdentifier.
    public func updateMedia(localIdentifier: String, with newItem: MomentsPostMediaItem) {
        updateMedia(where: { $0.localIdentifier == localIdentifier },
                    with: newItem)
    }

    /// Finds and updates matching attachments based on the given condition.
    public func updateMedia(
        where condition: (MomentsPostMediaItem) -> Bool,
        with newItem: MomentsPostMediaItem
    ) {
        if let index = mediaList.firstIndex(where: condition) {
            mediaList[index] = newItem
        }
    }
}

extension LocalPostEntity: CustomStringConvertible {
    public var description: String {
        var result = "LocalPostEntity: \n"
        result += "- localPostID: \(localPostID)\n"
        result += "- pubkey: \(pubkey)\n"
        result += "- createdAt: \(createdAt)\n"
        result += "- content count: \(content.count)\n"
        result += "- mediaList count: \(mediaList.count)\n"
        result += "- status: \(status)\n"
        if let error = lastError {
            result += "- lastError: \(error)\n"
        }
        result += "- updatedAt: \(updatedAt)\n"
        return result
    }
}
