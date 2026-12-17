//
//  ContactOpr.swift
//  MOSS
//

import Foundation
import WCDBSwift
import MossKit

/// Contact table operations.

public class ContactOpr: BaseOperator {
    public static let shared = ContactOpr()

    public let currentTableName = DatabaseTableName.contact

    /// Inserts a new contact.
    public func insert(
        pubkey: String,
        type: ApplicationTypeName?,
        nameLatin: String? = nil,
        isNotify: Bool = true
    ) throws {
        let object = ContactEntity(pubkey: pubkey, type: type, nameLatin: nameLatin)
        // Update the Latin letter index.
        if let user = UserMetadataOpr.shared.find(pubkey: pubkey) {
            object.nameLatin = user.aliasUserName.latinString()
        }
        try database.insertOrIgnore(object, intoTable: currentTableName)

        // Send notification.
        if isNotify {
            NotificationCenter.default.post(name: .ContactDidUpserted, object: pubkey)
        }
    }

    /// Updates the contact's Latin letters.
    public func updateNameLatin(pubkey: String, value: String) throws {
        guard let data = find(pubkey: pubkey) else {
            return
        }
        guard data.nameLatin != value else {
            return
        }
        data.nameLatin = value
        try database.update(
            table: currentTableName,
            on: [ContactEntity.Properties.nameLatin],
            with: data,
            where: ContactEntity.Properties.pubkey == pubkey
        )
        NotificationCenter.default.post(name: .ContactDidUpserted, object: pubkey)
    }

    /// Queries the specified contact.
    public func find(pubkey: String) -> ContactEntity? {
        let data: ContactEntity? = try? database.getObject(fromTable: currentTableName, where: ContactEntity.Properties.pubkey == pubkey)
        return data
    }

    /// Contact list.
    public func list() -> [ContactEntity] {
        var condition: Condition?

        let blocked: [String] = ContactRelationshipOpr.shared.blockedList()
        // Query contacts that are not blocked
        if blocked.count > 0 {
            let expr2 = ContactEntity.Properties.pubkey.notIn(blocked)
            condition = expr2
        }

        let data: [ContactEntity]? = try? database.getObjects(fromTable: currentTableName, where: condition)
        return data ?? []
    }

    /// Queries the ids of all contacts.
    public func chatIdList() -> [String] {
        let statementSelect = StatementSelect().select(ContactEntity.Properties.pubkey)
        statementSelect.from(currentTableName)

        if let data = try? database.getColumn(from: statementSelect) {
            let result = data.map { $0.stringValue }
            return result
        }
        return []
    }

    /// Deletes a contact; called when blocking or deleting.
    public func delete(pubkey: String) throws {
        try database.delete(fromTable: currentTableName, where: ContactEntity.Properties.pubkey == pubkey)
        // Notify the contact list to refresh
        NotificationCenter.default.post(name: .ContactDidUpserted, object: pubkey)
    }
}
