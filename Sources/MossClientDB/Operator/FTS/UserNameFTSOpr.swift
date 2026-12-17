//
//  UserNameFTSOpr.swift
//  MOSS
//

import Foundation
import MossKit
import WCDBSwift

public class UserNameFTSOpr: BaseOperator {
    public static let shared = UserNameFTSOpr()
    public let currentTableName = DatabaseVirtualTableName.userNameFTS

    private var userMetadataOpr: UserMetadataOpr {
        return UserMetadataOpr.shared
    }
    private var contactOpr: ContactOpr {
        return ContactOpr.shared
    }

    public func upsert(userMetadataEntity: UserMetadataEntity) throws {
        let pubkey = userMetadataEntity.pubkey

        let object = UserNameFTSEntity(
            pubkey: pubkey,
            name: userMetadataEntity.name,
            displayName: userMetadataEntity.displayName,
            alias: userMetadataEntity.alias,
            about: userMetadataEntity.about,
            remark: userMetadataEntity.remark
        )

        try database.run(transaction: { [weak self] _ in
            guard let self else { return }
            if self.find(pubkey: pubkey) != nil {
                // Update.
                try self.update(data: object)
            } else {
                // Insert.
                try self.insert(data: object)
            }
        })
    }

    /// Searches user names.
    public func search(keyword: String) throws -> [(userMetadata: UserMetadataEntity, contact: ContactEntity)] {
        let tableColumn = Column(named: currentTableName)
        let expr1 = tableColumn.match("\(keyword)*")

        let objects: [UserNameFTSEntity] = try database.getObjects(fromTable: currentTableName, where: expr1)

        let pubkeys = objects.compactMap { $0.pubkey }
        if pubkeys.isEmpty {
            return []
        }

        let result = try findUser(pubkeys: pubkeys)
        return result
    }

    /// Searches user names.
    public func _search(keyword: String) throws -> [UserNameFTSEntity] {
        let tableColumn = Column(named: currentTableName)
        let expr1 = tableColumn.match("\(keyword)*")

        let objects: [UserNameFTSEntity] = try database.getObjects(fromTable: currentTableName, where: expr1)
        return objects
    }

    /// Searches users in the block list.
    public func searchFromBlockedList(keyword: String) throws -> [(userMetadata: UserMetadataEntity, contact: ContactEntity)] {
        let tableColumn = Column(named: currentTableName)
        let expr1 = tableColumn.match("\(keyword)*")

        let objects: [UserNameFTSEntity] = try database.getObjects(fromTable: currentTableName, where: expr1)

        let pubkeys = objects.compactMap { $0.pubkey }
        if pubkeys.isEmpty {
            return []
        }

        // Get the block list
        let blockedList: [String] = ContactRelationshipOpr.shared.blockedList()
        let resultPubkeys = pubkeys.filter { blockedList.contains($0) }
        if resultPubkeys.isEmpty {
            return []
        }
        // Look up user info from the userMetadata table
        // The contact table isn't joined because some blocked users may not be contacts
        let metadatas = userMetadataOpr.find(pubkeys: resultPubkeys)
        let result = metadatas.map { metadata in
            let contact = ContactEntity(pubkey: metadata.pubkey, type: .moss, nameLatin: nil)
            return (userMetadata: metadata, contact: contact)
        }
        return result
    }

    /// Queries both the userMetadata table and the contact table.
    public func findUser(pubkeys: [String]) throws -> [(userMetadata: UserMetadataEntity, contact: ContactEntity)] {
        let c = DatabaseTableName.contact
        let m = DatabaseTableName.userMetadata

        let metadataProps = UserMetadataEntity.Properties.all.map {
            $0.in(table: m)
        }
        let contactProps = ContactEntity.Properties.all.map {
            $0.in(table: c)
        }

        let expr1 = ContactEntity.Properties.pubkey.in(table: c).in(pubkeys)
        let expr2 = ContactEntity.Properties.pubkey.in(table: c) == UserMetadataEntity.Properties.pubkey.in(table: m)

        let multiSelect = try database.prepareMultiSelect(
            on: metadataProps + contactProps,
            fromTables: [m, c]
        ).where(expr1 && expr2)

        // Some pubkeys may have no userMetadata, so prepareMultiSelect can't find their data
        // These pubkeys need to be queried separately
        var pubkeysNotFound: [String] = pubkeys

        var result: [(userMetadata: UserMetadataEntity, contact: ContactEntity)] = []
        while let multiObject = try? multiSelect.nextMultiObject() {
            let metadata = multiObject[m] as? UserMetadataEntity
            let contact = multiObject[c] as? ContactEntity
            if let metadata, let contact {
                // Remove pubkeys that were found from pubkeysNotFound
                pubkeysNotFound.removeAll { $0 == metadata.pubkey }
                result.append((userMetadata: metadata, contact: contact))
            }
        }

        // Query separately the pubkeys that prepareMultiSelect couldn't find
        for p in pubkeysNotFound {
            if let user = findUser(pubkey: p) {
                result.append(user)
            }
        }

        return result
    }
    public func findUser(pubkey: String) -> (userMetadata: UserMetadataEntity, contact: ContactEntity)? {
        if let contact = contactOpr.find(pubkey: pubkey) {
            var metadata: UserMetadataEntity
            if let m = userMetadataOpr.find(pubkey: pubkey) {
                metadata = m
            } else {
                metadata = UserMetadataEntity(pubkey: pubkey)
            }
            return (userMetadata: metadata, contact: contact)
        } else {
            return nil
        }
    }

    private func find(pubkey: String) -> UserNameFTSEntity? {
        let data: UserNameFTSEntity? = try? database.getObject(fromTable: currentTableName, where: UserNameFTSEntity.Properties.pubkey == pubkey)
        return data
    }

    private func insert(data: UserNameFTSEntity) throws {
        try database.insert(data, intoTable: currentTableName)
    }

    private func update(data object: UserNameFTSEntity) throws {
        try database.update(
            table: currentTableName,
            on: [
                UserNameFTSEntity.Properties.name,
                UserNameFTSEntity.Properties.displayName,
                UserNameFTSEntity.Properties.alias,
                UserNameFTSEntity.Properties.remark
            ],
            with: object,
            where: UserNameFTSEntity.Properties.pubkey == object.pubkey
        )
    }
}
