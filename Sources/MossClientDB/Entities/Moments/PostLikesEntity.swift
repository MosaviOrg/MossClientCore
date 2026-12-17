//
//  PostLikesEntity.swift
//  MOSS
//

import Foundation
import MossKit
import WCDBSwift

/// Like.
public final class PostLikesEntity: TableCodable {
    public let postId: String
    public let likeId: String
    public var authorPubkey: String
    public var publishedAt: Int

    public enum CodingKeys: String, CodingTableKey {
        // swiftlint:disable:next nesting
        public typealias Root = PostLikesEntity
        public static let objectRelationalMapping = TableBinding(CodingKeys.self) {
            BindColumnConstraint(likeId, isPrimary: true)
            BindColumnConstraint(postId, defaultTo: "")
            BindColumnConstraint(authorPubkey, defaultTo: "")
            BindColumnConstraint(publishedAt, defaultTo: 0)

            BindIndex(postId, namedWith: "_idx_likes_post_id")
        }

        case postId = "post_id"
        case likeId = "like_id"
        case authorPubkey = "author_pubkey"
        case publishedAt = "published_at"
    }

    public init(
        postId: String,
        likeId: String,
        authorPubkey: String,
        publishedAt: Int
    ) {
        self.postId = postId
        self.likeId = likeId
        self.authorPubkey = authorPubkey
        self.publishedAt = publishedAt
    }
}

extension PostLikesEntity: CustomStringConvertible {
    public var description: String {
        var result = "PostLikesEntity: \n"
        result += "  postId: \(postId)\n"
        result += "  likeId: \(likeId)\n"
        result += "  authorPubkey: \(authorPubkey)\n"
        result += "  publishedAt: \(publishedAt)\n"
        return result
    }
}
