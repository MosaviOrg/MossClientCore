//
//  PostLikesOpr.swift
//  MOSS
//

import Foundation
import MossKit
import WCDBSwift

public class PostLikesOpr: BaseOperator {
    public static let shared = PostLikesOpr()

    public let tableName = DatabaseTableName.postLikes

    public func insert(likes: [PostLikesEntity], for postId: String) throws {
        // Delete all likes of the specified post.
        delete(postId: postId)
        // Batch-insert all likes.
        if !likes.isEmpty {
            try database.insertOrReplace(likes, intoTable: tableName)
        }
    }

    public func batchInsertWithoutTransaction(_ likes: [PostLikesEntity], for postIds: [String]) throws {
        // Delete likes of all related posts.
        delete(postIds: postIds)

        // Batch-insert all likes.
        if !likes.isEmpty {
            try database.insertOrReplace(likes, intoTable: tableName)
        }
    }

    /// Finds all likes for the specified post ID.
    public func find(postID: String) -> [PostLikesEntity] {
        let condition = PostLikesEntity.Properties.postId == postID
        return (try? database.getObjects(fromTable: tableName, where: condition)) ?? []
    }

    /// Finds all likes for the specified post ID.
    public func find(postIds: [String]) -> [String: [PostLikesEntity]] {
        var result: [String: [PostLikesEntity]] = [:]
        guard !postIds.isEmpty else { return result }

        let condition = PostLikesEntity.Properties.postId.in(postIds)
        let data: [PostLikesEntity]? = try? database.getObjects(fromTable: tableName, where: condition)

        guard let data else { return result }

        for like in data {
            var list = result[like.postId] ?? []
            list.append(like)
            result[like.postId] = list
        }

        return result
    }

    /// Inserts a single like.
    public func insert(_ like: PostLikesEntity) throws {
        try database.insertOrReplace(like, intoTable: tableName)
    }

    /// Deletes the like with the specified like ID.
    public func delete(_ likeID: String) {
        try? database.delete(fromTable: tableName, where: PostLikesEntity.Properties.likeId == likeID)
    }

    /// Deletes all likes of the specified post.
    public func delete(postId: String) {
        try? database.delete(fromTable: tableName, where: PostLikesEntity.Properties.postId == postId)
    }

    /// Deletes all likes of the specified post.
    public func delete(postIds: [String]) {
        try? database.delete(fromTable: tableName, where: PostLikesEntity.Properties.postId.in(postIds))
    }
}
