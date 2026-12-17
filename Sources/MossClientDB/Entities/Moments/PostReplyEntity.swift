//
//  PostReplyEntity.swift
//  MOSS
//

import Foundation
import MossKit
import WCDBSwift

/// Reply entity, representing a reply to a post.
public final class PostReplyEntity: TableCodable {
    /// Reply ID.
    public let replyId: String
    /// ID of the post this reply belongs to.
    public let postId: String
    /// Author public key.
    public let authorPubkey: String
    /// Public key of the user being replied to.
    public let replyToPubkey: String?
    /// Reply text content.
    public var content: String
    /// Media content in the reply.
    public var mediaList: [MomentsPostMediaItem]?
    /// Reply publish timestamp.
    public var publishedAt: Int64

    public var parsedTexts: [ParsedText] = []

    public enum CodingKeys: String, CodingTableKey {
        // swiftlint:disable:next nesting
        public typealias Root = PostReplyEntity
        public static let objectRelationalMapping = TableBinding(CodingKeys.self) {
            BindColumnConstraint(replyId, isPrimary: true)
            BindColumnConstraint(content, defaultTo: "")
            BindColumnConstraint(authorPubkey, defaultTo: "")
            BindColumnConstraint(publishedAt, defaultTo: 0)
            BindColumnConstraint(parsedTexts, defaultTo: "[]")

            // Create an index to speed up queries by postId.
            BindIndex(postId, namedWith: "_idx_reply_post_id")
            BindIndex(publishedAt, namedWith: "_idx_reply_published_at")
        }

        case postId = "post_id"
        case replyId = "reply_id"
        case authorPubkey = "author_pubkey"
        case replyToPubkey = "reply_to_pubkey"
        case content
        case mediaList = "media_list"
        case publishedAt = "published_at"
        case parsedTexts = "parsed_texts"
    }

    public init(
        replyId: String,
        postId: String,
        authorPubkey: String,
        replyToPubkey: String? = nil,
        content: String,
        mediaList: [MomentsPostMediaItem]? = nil,
        publishedAt: Int64
    ) {
        self.replyId = replyId
        self.postId = postId
        self.authorPubkey = authorPubkey
        self.replyToPubkey = replyToPubkey
        self.content = content
        self.mediaList = mediaList
        self.publishedAt = publishedAt
        self.parsedTexts = parseEventContent(content)
    }
}

extension PostReplyEntity: CustomStringConvertible {
    public var description: String {
        var result = "PostReplyEntity: \n"
        result += "replyId: \(replyId)\n"
        result += "postId: \(postId)\n"
        result += "authorPubkey: \(authorPubkey)\n"
        if let replyToPubkey {
            result += "replyToPubkey: \(replyToPubkey)\n"
        }
        result += "content: \(content)\n"
        result += "publishedAt: \(publishedAt)\n"
        return result
    }
}
