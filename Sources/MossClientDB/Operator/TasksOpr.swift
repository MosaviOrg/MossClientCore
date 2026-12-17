//
//  TasksOpr.swift
//  MOSS
//

import WCDBSwift
import MossKit

public class TasksOpr: BaseOperator {
    public static let shared = TasksOpr()
    public let currentTableName = DatabaseTableName.tasks

    /// Adds a task.
    public func insert(type: TasksEntity.TaskType, params: String) throws {
        let task = TasksEntity(id: 0, type: type, params: params)
        try database.insert(task, intoTable: currentTableName)
    }

    /// Adds tasks in batch.
    public func insert(type: TasksEntity.TaskType, paramsList: [String]) throws {
        let tasks = paramsList.map { params in
            TasksEntity(id: 0, type: type, params: params)
        }
        try database.insert(tasks, intoTable: currentTableName)
    }

    /// Finds tasks.
    public func list(type: TasksEntity.TaskType, status: TasksEntity.Status = .pending, limit: Int = 10) -> [TasksEntity] {
        let condition = TasksEntity.CodingKeys._type == type.rawValue && TasksEntity.CodingKeys._status == status.rawValue
        let data: [TasksEntity]? = try? database.getObjects(
            fromTable: currentTableName,
            where: condition,
            orderBy: [TasksEntity.Properties.createdAt.order(.descending)],
            limit: limit
        )
        return data ?? []
    }

    public func delete(ids: [Int]) throws {
        let condition = TasksEntity.Properties.id.in(ids)
        try database.delete(fromTable: currentTableName, where: condition)
    }
}
