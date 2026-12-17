//
//  ChannelNameFTSOpr.swift
//  MOSS
//

import Foundation
import MossKit
import WCDBSwift

public class ChannelNameFTSOpr: BaseOperator {
    public static let shared = ChannelNameFTSOpr()
    public let currentTableName = DatabaseVirtualTableName.channelNameFTS

    private var channelMetadataOpr: ChannelMetadataOpr {
        return ChannelMetadataOpr.shared
    }

    public func upsert(channelMetadataEntity: ChannelMetadataEntity) throws {
        let id = channelMetadataEntity.id
        let object = ChannelNameFTSEntity(
            id: id,
            name: channelMetadataEntity.name,
            remark: channelMetadataEntity.remark
        )

        try database.run(transaction: { [weak self] _ in
            guard let self else { return }
            if let oldData = self.find(id: id) {
                if oldData.name == object.name && oldData.remark == object.remark {
                    return
                }
                try self.update(data: object)
            } else {
                try self.insert(data: object)
            }
        })
    }

    /// Searches channel names and remarks.
    public func search(keyword: String) throws -> [ChannelMetadataEntity] {
        let tableColumn = Column(named: currentTableName)
        let expr = tableColumn.match("\(keyword)*")
        let objects: [ChannelNameFTSEntity] = try database.getObjects(fromTable: currentTableName, where: expr)

        let ids = objects.compactMap { $0.id }
        if ids.isEmpty {
            return []
        }

        let existingFromChat = ChatOpr.shared.existingIds(ids: ids)
        return channelMetadataOpr.find(ids: existingFromChat)
    }

    public func delete(id: String) throws {
        try database.delete(fromTable: currentTableName, where: ChannelNameFTSEntity.Properties.id == id)
    }

    private func find(id: String) -> ChannelNameFTSEntity? {
        let data: ChannelNameFTSEntity? = try? database.getObject(fromTable: currentTableName, where: ChannelNameFTSEntity.Properties.id == id)
        return data
    }

    private func insert(data: ChannelNameFTSEntity) throws {
        try database.insert(data, intoTable: currentTableName)
    }

    private func update(data object: ChannelNameFTSEntity) throws {
        try database.update(
            table: currentTableName,
            on: [
                ChannelNameFTSEntity.Properties.name,
                ChannelNameFTSEntity.Properties.remark
            ],
            with: object,
            where: ChannelNameFTSEntity.Properties.id == object.id
        )
    }
}
