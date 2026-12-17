//
//  CreatedAtVerifierOpr.swift
//  MOSS
//

import Foundation
import MossKit
import WCDBSwift

public class CreatedAtVerifierOpr: BaseOperator {
    /// The persisted type is defined by Database to avoid Database depending back on the upper-layer Relay implementation.
    public typealias VerifyId = String

    /// CodingKeys match the original Relay type so existing JSON data can still be read.
    public struct VerifyData: Codable {
        public let createdAt: Int64
        public let data: String?

        public init(createdAt: Int64, data: String?) {
            self.createdAt = createdAt
            self.data = data
        }

        enum CodingKeys: String, CodingKey {
            case createdAt
            case data
        }
    }

    public static let shared = CreatedAtVerifierOpr()

    public let currentTableName = DatabaseTableName.createdAtVerifier

    /// Inserts or updates the setting.
    public func upsert(name: VerifyId, value: VerifyData) throws {
        if let stringValue = value.toJsonString() {
            let object = CreatedAtVerifierEntity(name: name, value: stringValue)
            try database.insertOrReplace(object, intoTable: currentTableName)
        }
    }

    public func findByName(name: VerifyId) -> VerifyData? {
        let condition: Condition = CreatedAtVerifierEntity.Properties.name == name
        let data: CreatedAtVerifierEntity? = try? database.getObject(fromTable: currentTableName, where: condition)
        if let stringValue = data?.value {
            return try? stringValue.parse(to: VerifyData.self)
        }
        return nil
    }
}
