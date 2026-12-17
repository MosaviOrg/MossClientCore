//
//  SettingsOpr.swift
//  MOSS
//

import Foundation
import MossKit
import WCDBSwift

/// Keys for SettingsEntity.
/// - Usage: Extend this struct and define static properties.
public struct SettingsEntityName: Equatable {
    public var rawValue: String

    public static func registerName(_ rawValue: String) -> Self {
        return Self.init(rawValue: rawValue)
    }
}

public class SettingsOpr: BaseOperator {
    public static let shared = SettingsOpr()

    public let currentTableName = DatabaseTableName.settings

    /// Inserts or updates a setting.
    public func upsert<T: Encodable>(name: SettingsEntityName, value: T) throws {
        if let stringValue = value.toJsonString() {
            let object = SettingsEntity(name: name.rawValue, value: stringValue)
            try database.insertOrReplace(object, intoTable: currentTableName)
        }
    }

    public func findByName<T: Decodable>(name: SettingsEntityName) -> T? {
        let data: SettingsEntity? = try? database.getObject(fromTable: currentTableName, where: SettingsEntity.Properties.name == name.rawValue)
        if let stringValue = data?.value {
            return try? stringValue.parse(to: T.self)
        }
        return nil
    }

    /// Updates the since value.
    public func upsertSince(name: SettingsEntityName, value: Int) throws {
        let data: Int? = findByName(name: name)
        if let data, data >= value {
            return
        }

        try upsert(name: name, value: value)
    }

    /// Updates the until value.
    public func upsertUntil(name: SettingsEntityName, value: Int) throws {
        let data: Int? = findByName(name: name)
        if let data, data <= value {
            return
        }

        try upsert(name: name, value: value)
    }

    public func delete(name: SettingsEntityName) throws {
        try database.delete(fromTable: currentTableName, where: SettingsEntity.Properties.name == name.rawValue)
    }
}
