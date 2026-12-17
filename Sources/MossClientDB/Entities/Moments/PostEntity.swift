//
//  PostEntity.swift
//  MOSS
//

import Foundation
import MossKit
import WCDBSwift

/// Post entity, representing a single post in the social feed.
public final class PostEntity: TableCodable {
    /// Post ID.
    public let postId: String
    /// Author public key.
    public let authorPubkey: String
    /// Post publish timestamp.
    public let publishedAt: Int64
    /// Post text content.
    public var content: String
    /// Media content in the post (links, images, etc.).
    public var mediaList: [MomentsPostMediaItem] = []
    /// Number of likes.
    public var likesCount: Int
    /// Number of replies.
    public var repliesCount: Int

    public var parsedTexts: [ParsedText] = []

    // MARK: - Non-persisted Properties
    /// Public keys of users who liked this post.
    public var likesList: [PostLikesEntity] = []
    public var replyList: [PostReplyEntity] = []

    public enum CodingKeys: String, CodingTableKey {
        // swiftlint:disable:next nesting
        public typealias Root = PostEntity
        public static let objectRelationalMapping = TableBinding(CodingKeys.self) {
            BindColumnConstraint(postId, isPrimary: true)
            BindColumnConstraint(content, defaultTo: "")
            BindColumnConstraint(mediaList, defaultTo: "[]")
            BindColumnConstraint(likesCount, defaultTo: 0)
            BindColumnConstraint(repliesCount, defaultTo: 0)
            BindColumnConstraint(parsedTexts, defaultTo: "[]")

            BindIndex(authorPubkey, namedWith: "_idx_post_author_pubkey")
            BindIndex(publishedAt, namedWith: "_idx_post_published_at")
        }

        case postId = "post_id"
        case authorPubkey = "author_pubkey"
        case content
        case mediaList = "media_list"
        case likesCount = "likes_count"
        case repliesCount = "replies_count"
        case publishedAt = "published_at"
        case parsedTexts = "parsed_texts"
    }

    public init(
        postId: String,
        publishedAt: Int64,
        authorPubkey: String,
        content: String,
        mediaList: [MomentsPostMediaItem] = [],
        likesCount: Int? = nil,
        repliesCount: Int? = nil,
        likesList: [PostLikesEntity]? = nil,
        replyList: [PostReplyEntity]? = nil
    ) {
        self.postId = postId
        self.publishedAt = publishedAt
        self.authorPubkey = authorPubkey
        self.content = content
        self.mediaList = mediaList
        self.likesCount = likesCount ?? 0
        self.repliesCount = repliesCount ?? 0
        self.parsedTexts = parseEventContent(content)
        self.likesList = likesList ?? []
        self.replyList = replyList ?? []
    }
}

extension PostEntity: CustomStringConvertible {
    public var description: String {
        var result = "PostEntity: \n"
        result += "- postId: \(postId)\n"
        result += "- authorPubkey: \(authorPubkey)\n"
        result += "- content count: \(content.count)\n"
        result += "- mediaList count: \(mediaList.count)\n"
        result += "- likesCount: \(likesCount)\n"
        result += "- repliesCount: \(repliesCount)\n"
        result += "- publishedAt: \(publishedAt)\n"
        return result
    }
}
