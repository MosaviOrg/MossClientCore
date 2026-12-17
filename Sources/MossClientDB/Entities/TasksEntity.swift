//
//  TasksEntity.swift
//  MOSS
//

import Foundation
import MossKit
import WCDBSwift

/// Task entity that stores task-related information.
public final class TasksEntity: TableCodable {
    /// Task ID, auto-increment primary key.
    public let id: Int
    /// Task type.
    public let _type: Int
    /// Task parameters as a JSON string.
    public var params: String
    /// Task status, 0: failed, 1: pending, 2: completed.
    public var _status: Int
    /// Creation time, 13-digit timestamp in milliseconds.
    public var createdAt: Int64

    /// Defines whether to insert using auto-increment.
    public var isAutoIncrement: Bool { return true }
    /// Used to get the primary key value after an auto-increment insert.
    public var lastInsertedRowID: Int64 = 0

    public enum CodingKeys: String, CodingTableKey {
        // swiftlint:disable:next nesting
        public typealias Root = TasksEntity
        public static let objectRelationalMapping = TableBinding(CodingKeys.self) {
            BindColumnConstraint(id, isPrimary: true, orderBy: .ascending, isAutoIncrement: true)
        }

        case id
        case _type = "type"
        case params
        case _status = "status"
        case createdAt = "created_at"
    }

    public init(id: Int, type: TaskType, params: String, status: Status = .pending, createdAt: Int64 = Int64(Date().currentTimeMillis)) {
        self.id = id
        self._type = type.rawValue
        self.params = params
        self._status = status.rawValue
        self.createdAt = createdAt
    }
}

extension TasksEntity {
    public var type: TaskType? {
        return TaskType(rawValue: _type)
    }
    public var status: Status {
        return Status(rawValue: _status) ?? .completed
    }
}

extension TasksEntity {
    /// Task status.
    public enum Status: Int {
        case failed = 0
        case pending = 1
        case completed = 2
    }

    /// Task type.
    public enum TaskType: Int {
        /// Burn after reading.
        case syncBAR = 1
        /// Retry task when the group owner fails to sync members.
        case syncGroupMember = 2
        /// Retry task when updating the group genkey fails.
        case updateGenkey = 3
    }
}

extension TasksEntity: CustomStringConvertible {
    public var description: String {
        var result = "TasksEntity: \n"
        result += "id: \(id)\n"
        result += "type: \(String(describing: type))\n"
        result += "params: \(params)\n"
        result += "status: \(status)\n"
        result += "createdAt: \(createdAt)\n"
        return result
    }
}
