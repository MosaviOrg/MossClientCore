//
//  PostReplyOpr.swift
//  MOSS
//

import Foundation
import MossKit
import WCDBSwift

public class PostReplyOpr: BaseOperator {
    public static let shared = PostReplyOpr()

    public let tableName = DatabaseTableName.postReply

    public func insert(_ reply: PostReplyEntity) throws {
        try database.insertOrReplace(reply, intoTable: tableName)
    }

    /// Overwrites all replies of the specified post: clears them first, then inserts.
    public func insert(replies: [PostReplyEntity], for postId: String) throws {
        // Delete all replies of the specified post.
        delete(postId: postId)
        // Batch-insert all replies.
        if !replies.isEmpty {
            try database.insertOrReplace(replies, intoTable: tableName)
        }
    }

    public func batchInsertWithoutTransaction(_ replies: [PostReplyEntity], for postIds: [String]) throws {
        // Delete replies of all related posts.
        delete(postIds: postIds)

        // Batch-insert all replies.
        if !replies.isEmpty {
            try database.insertOrReplace(replies, intoTable: tableName)
        }
    }

    public func find(postID: String) -> [PostReplyEntity] {
        let condition = PostReplyEntity.Properties.postId == postID
        let data: [PostReplyEntity]? = try? database.getObjects(fromTable: tableName, where: condition)
        return data ?? []
    }

    /// Finds all replies for the specified post ID.
    public func find(postIds: [String]) -> [String: [PostReplyEntity]] {
        var result: [String: [PostReplyEntity]] = [:]
        guard !postIds.isEmpty else { return result }

        let condition = PostReplyEntity.Properties.postId.in(postIds)
        let data: [PostReplyEntity]? = try? database.getObjects(fromTable: tableName, where: condition)

        guard let data else { return result }

        for reply in data {
            var list = result[reply.postId] ?? []
            list.append(reply)
            result[reply.postId] = list
        }

        return result
    }

    /// Deletes a comment.
    public func delete(_ replyId: String) {
        let condition = PostReplyEntity.Properties.replyId == replyId
        try? database.delete(fromTable: tableName, where: condition)
    }

    /// Deletes all replies of the specified post.
    public func delete(postId: String) {
        let condition = PostReplyEntity.Properties.postId == postId
        try? database.delete(fromTable: tableName, where: condition)
    }

    /// Finds all replies for the specified post ID.
    public func delete(postIds: [String]) {
        guard !postIds.isEmpty else { return }
        let condition = PostReplyEntity.Properties.postId.in(postIds)
        try? database.delete(fromTable: tableName, where: condition)
    }
}
