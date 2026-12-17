//
//  GiftWrapRecordOpr.swift
//  MOSS
//

import Foundation
import MossKit
import WCDBSwift

public class GiftWrapRecordOpr: BaseOperator {
    public static let shared = GiftWrapRecordOpr()
    public let currentTableName = DatabaseTableName.giftWrapRecord

    public func insert(
        rumorId: String,
        giftWrapId: String,
        wrapperPrivateKey: String = "",
        wrapperPubkey: String? = nil
    ) throws {
        let object = GiftWrapRecordEntity(
            rumorId: rumorId,
            giftWrapId: giftWrapId,
            wrapperPrivateKey: wrapperPrivateKey,
            wrapperPubkey: wrapperPubkey
        )
        try database.insertOrReplace(object, intoTable: currentTableName)
    }

    /// Fills in the gift wrap signer for records written by earlier versions without wrapperPubkey.
    /// Only fills when giftWrapId matches the record, and never overwrites an existing value.
    public func fillWrapperPubkeyIfMissing(rumorId: String, giftWrapId: String, wrapperPubkey: String) {
        guard let record = find(rumorId: rumorId),
              record.giftWrapId == giftWrapId,
              (record.wrapperPubkey ?? "").isEmpty,
              record.wrapperPrivateKey.isEmpty else {
            return
        }
        try? database.update(
            table: currentTableName,
            on: [GiftWrapRecordEntity.Properties.wrapperPubkey],
            with: [wrapperPubkey],
            where: GiftWrapRecordEntity.Properties.rumorId == rumorId
        )
    }

    public func find(rumorId: String) -> GiftWrapRecordEntity? {
        let data: GiftWrapRecordEntity? = try? database.getObject(
            fromTable: currentTableName,
            where: GiftWrapRecordEntity.Properties.rumorId == rumorId
        )
        return data
    }

    public func find(rumorIds: [String]) -> [GiftWrapRecordEntity] {
        guard !rumorIds.isEmpty else { return [] }
        let condition = GiftWrapRecordEntity.Properties.rumorId.in(rumorIds)
        let data: [GiftWrapRecordEntity]? = try? database.getObjects(fromTable: currentTableName, where: condition)
        return data ?? []
    }

    public func find(giftWrapId: String) -> GiftWrapRecordEntity? {
        let data: GiftWrapRecordEntity? = try? database.getObject(
            fromTable: currentTableName,
            where: GiftWrapRecordEntity.Properties.giftWrapId == giftWrapId
        )
        return data
    }

    public func find(giftWrapIds: [String]) -> [GiftWrapRecordEntity] {
        guard !giftWrapIds.isEmpty else { return [] }
        let condition = GiftWrapRecordEntity.Properties.giftWrapId.in(giftWrapIds)
        let data: [GiftWrapRecordEntity]? = try? database.getObjects(fromTable: currentTableName, where: condition)
        return data ?? []
    }
}
