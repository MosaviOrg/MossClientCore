//
//  PostOpr+Local.swift
//  MOSS
//

import WCDBSwift
import MossKit

extension PostOpr {

    /// Returns local posts, sorted by time ascending.
    public func localPostList() -> [LocalPostEntity] {
        let order = LocalPostEntity.Properties.createdAt.order(.descending)
        let list: [LocalPostEntity]? = try? database.getObjects(
            fromTable: localPostTableName,
            orderBy: [order]
        )
        return list ?? []
    }

    public func findLocalPost(localPostID: String) -> LocalPostEntity? {
        let condition = LocalPostEntity.Properties.localPostID == localPostID
        return try? database.getObject(fromTable: localPostTableName, where: condition)
    }

    public func insertLocalPost(_ post: LocalPostEntity) throws {
        try database.insert([post], intoTable: localPostTableName)
    }

    public func updateLocalPost(_ post: LocalPostEntity) throws {
        let condition = LocalPostEntity.Properties.localPostID == post.localPostID
        try database.update(table: localPostTableName, on: LocalPostEntity.Properties.all, with: post, where: condition)
    }

    public func deleteLocalPost(_ localPostID: String) throws {
        let condition = LocalPostEntity.Properties.localPostID == localPostID
        try database.delete(fromTable: localPostTableName, where: condition)
    }
}
