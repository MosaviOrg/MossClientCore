//
//  MomentsPrivacyOpr.swift
//  MOSS
//

import WCDBSwift
import MossKit

public class MomentsPrivacyOpr: BaseOperator {
    public static let shared = MomentsPrivacyOpr()

    public let tableName = DatabaseTableName.momentsPrivacy

    public func upsertPrivacy(entity: MomentsPrivacyEntity) throws {
        try database.insertOrReplace(entity, intoTable: tableName)
    }

    public func findPrivacy(pubkey: String) -> MomentsPrivacyEntity? {
        let condition = MomentsPrivacyEntity.Properties.pubkey == pubkey
        return try? database.getObject(fromTable: tableName, where: condition)
    }

    public func updateSelfPrivacy(backgroundURL: URL?) {
        let findEntity = findPrivacy(pubkey: myPubkey)
        guard let findEntity else {
            return
        }
        findEntity.backgroundURL = backgroundURL
        try? upsertPrivacy(entity: findEntity)
    }
}
