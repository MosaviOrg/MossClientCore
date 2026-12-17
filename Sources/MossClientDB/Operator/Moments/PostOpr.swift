//
//  PostOpr.swift
//  MOSS
//

import Foundation
import MossKit
import WCDBSwift

public class PostOpr: BaseOperator {
    public static let shared = PostOpr()
    public let squarePostTableName = DatabaseTableName.squarePost
    public let userPostTableName = DatabaseTableName.userPost
    public let localPostTableName = DatabaseTableName.localPost

    public var likesOpr: PostLikesOpr {
        PostLikesOpr.shared
    }

    public var replyOpr: PostReplyOpr {
        PostReplyOpr.shared
    }

    /// Inserts a single post into the square and user tables.
    public func insert(_ post: PostEntity) throws {
        try database.run(transaction: { [weak self] _ in
            guard let self else { return }
            try database.insertOrReplace(post, intoTable: self.squarePostTableName)
            try database.insertOrReplace(post, intoTable: self.userPostTableName)

            try self.likesOpr.insert(likes: post.likesList, for: post.postId)
            try self.replyOpr.insert(replies: post.replyList, for: post.postId)
        })
    }

    /// Inserts multiple posts into the table for the given source, deleting existing posts from the same source.
    public func insert(_ posts: [PostEntity], source: MomentsPostSource) throws {
        try database.run(transaction: { [weak self] _ in
            guard let self else { return }
            // Delete existing posts from the same source.
            try delete(source: source)

            if posts.isEmpty { return }

            switch source {
            case .square:
                try database.insertOrReplace(posts, intoTable: self.squarePostTableName)
            case .user:
                try database.insertOrReplace(posts, intoTable: self.userPostTableName)
            }

            let postIds = posts.map { $0.postId }
            // Collect likes from all posts.
            let allLikes = posts.flatMap { $0.likesList }
            // Process all likes at once.
            // Get all post IDs to process.
            try self.likesOpr.batchInsertWithoutTransaction(allLikes, for: postIds)

            // Replies of all posts.
            let allReplies = posts.flatMap { $0.replyList }
            try self.replyOpr.batchInsertWithoutTransaction(allReplies, for: postIds)
        })
    }

    /// Fully updates the PostEntity with the given postId in the square and user tables.
    /// - Parameter post: The PostEntity instance to update.
    public func updatePost(_ post: PostEntity) throws {
        let condition = PostEntity.Properties.postId == post.postId
        try database.run(transaction: { [weak self] _ in
            guard let self else { return }
            // Update the square post (no error even if it does not exist).
            try database.update(
                table: squarePostTableName,
                on: PostEntity.Properties.all,
                with: post,
                where: condition
            )
            // Update the user post.
            try database.update(
                table: userPostTableName,
                on: PostEntity.Properties.all,
                with: post,
                where: condition
            )

            // Update likes and replies.
            try? likesOpr.insert(likes: post.likesList, for: post.postId)
            try? replyOpr.insert(replies: post.replyList, for: post.postId)
        })
    }

    /// Deletes the PostEntity with the given postId from the square and user tables.
    public func deletePost(id: String) throws {
        let condition = PostEntity.Properties.postId == id
        try database.run(transaction: { [weak self] _ in
            guard let self else { return }
            try database.delete(fromTable: squarePostTableName, where: condition)
            try database.delete(fromTable: userPostTableName, where: condition)
        })
    }

    /// Finds the post with the specified ID (any source, square first).
    public func findPost(id: String, pubkey: String? = nil) -> PostEntity? {
        if let post = findPost(id: id, source: .square) {
            return post
        }
        if let pubkey {
            return findPost(id: id, source: .user(pubkey))
        }
        return nil
    }

    /// Finds the post with the specified ID and source.
    public func findPost(id: String, source: MomentsPostSource) -> PostEntity? {
        let condition = PostEntity.Properties.postId == id
        var post: PostEntity?
        switch source {
        case .square:
            post = try? database.getObject(fromTable: squarePostTableName, where: condition)
        case .user(let pubkey):
            let userCondition = PostEntity.Properties.authorPubkey == pubkey
            post = try? database.getObject(
                fromTable: userPostTableName,
                where: condition && userCondition
            )
        }

        guard let post else { return nil }

        // Fetch the like list.
        let likes = likesOpr.find(postID: id)
        post.likesList = likes

        // Fetch the reply list.
        let replyList = replyOpr.find(postID: id)
        post.replyList = replyList

        return post
    }

    /// Finds all posts from the specified source.
    /// - Parameter source: The source identifier.
    public func find(source: MomentsPostSource) -> [PostEntity] {
        var data: [PostEntity]?
        switch source {
        case .square:
            data = try? database.getObjects(fromTable: squarePostTableName)
        case .user(let pubkey):
            data = try? database.getObjects(fromTable: userPostTableName, where: PostEntity.Properties.authorPubkey == pubkey)
        }

        guard let data else { return [] }

        // Fetch the like list.
        let postIds = data.map { $0.postId }
        let allLikes = likesOpr.find(postIds: postIds)
        data.forEach { post in
            post.likesList = allLikes[post.postId] ?? []
        }

        // Fetch the reply list.
        let allReplies = replyOpr.find(postIds: postIds)
        data.forEach { post in
            post.replyList = allReplies[post.postId] ?? []
        }

        return data
    }

    /// Deletes all posts from the specified source.
    /// - Parameter source: The source identifier.
    public func delete(source: MomentsPostSource) throws {
        switch source {
        case .square:
            try database.delete(fromTable: squarePostTableName)
        case .user(let pubkey):
            try database.delete(fromTable: userPostTableName, where: PostEntity.Properties.authorPubkey == pubkey)
        }
    }
}
