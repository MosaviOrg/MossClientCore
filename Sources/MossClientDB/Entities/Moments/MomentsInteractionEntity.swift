//
//  MomentsInteraction.swift
//  MOSS
//

import Foundation
import MossKit
import WCDBSwift

/// Moments interaction data.
public final class MomentsInteractionEntity: TableCodable {
    public let postId: String
    public let id: String
    public let authorPubkey: String
    public var type: String
    // JSON string.
    public var post: String
    // JSON string.
    public var likes: String?
    // JSON string.
    public var reply: String?

    // Time stored in the database, 13-digit timestamp.
    public var insertedAt: Int64

    public enum CodingKeys: String, CodingTableKey {
        // swiftlint:disable:next nesting
        public typealias Root = MomentsInteractionEntity
        public static let objectRelationalMapping = TableBinding(CodingKeys.self) {
            BindColumnConstraint(id, isPrimary: true)
            BindColumnConstraint(insertedAt, defaultTo: 0)

            BindIndex(insertedAt.asIndex(orderBy: .descending), namedWith: "_idx_post_interaction_inserted_at")
        }

        case postId = "post_id"
        case id
        case authorPubkey = "author_pubkey"
        case type
        case post
        case likes
        case reply
        case insertedAt = "inserted_at"
    }

    public init(
        postId: String,
        id: String,
        authorPubkey: String,
        type: String,
        post: String,
        likes: String? = nil,
        reply: String? = nil
    ) {
        self.postId = postId
        self.id = id
        self.authorPubkey = authorPubkey
        self.type = type
        self.post = post
        self.likes = likes
        self.reply = reply
        self.insertedAt = Int64(Date().currentTimeMillis)
    }
}

extension MomentsInteractionEntity: CustomStringConvertible {
    public var description: String {
        var result = "MomentsInteractionEntity: \n"
        result += "postId: \(postId)\n"
        result += "id: \(id)\n"
        result += "authorPubkey: \(authorPubkey)\n"
        result += "type: \(type)\n"
        result += "insertedAt: \(insertedAt)\n"
        result += "post: \(post)\n"
        result += "likes: \(String(describing: likes))\n"
        result += "reply: \(String(describing: reply))\n"
        return result
    }
}
