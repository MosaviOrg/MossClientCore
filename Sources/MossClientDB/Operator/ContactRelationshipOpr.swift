//
//  ContactRelationshipOpr.swift
//  MOSS
//

import Foundation
import MossKit
import MossNostrKit
import WCDBSwift

// After deletion, re-adding a friend doesn't require the other party's confirmation; they become friends directly
public class ContactRelationshipOpr: BaseOperator {
    public static let shared = ContactRelationshipOpr()

    public let currentTableName = DatabaseTableName.contactRelationship

    private var userMetadataOpr: UserMetadataOpr {
        return UserMetadataOpr.shared
    }

    public func upsert(
        event: ContactRelationshipEvent,
        content: ContactRelationshipContent,
        applicationName: ApplicationTypeName,
        isNotify: Bool = true
    ) throws {
        let sourceKey = event.pubkey
        guard let targetKey = event.identifier else {
            return
        }

        let object = ContactRelationshipEntity(
            sourceKey: sourceKey,
            targetKey: targetKey,
            state: content.state,
            text: content.text,
            stateTime: content.stateTime,
            type: applicationName,
            deleted: content.deleted,
            deletedTime: content.deletedTime,
            blocked: content.blocked,
            blockedTime: content.blockedTime
        )
        // object already contains all the info; insert directly
        if find(sourceKey: sourceKey, targetKey: targetKey) != nil {
            try database.update(
                table: currentTableName,
                on: ContactRelationshipEntity.Properties.all,
                with: object,
                where: ContactRelationshipEntity.Properties.sourceKey == sourceKey && ContactRelationshipEntity.Properties.targetKey == targetKey
            )
        } else {
            try database.insertOrReplace(object, intoTable: currentTableName)
        }
        // Send notification.
        if isNotify {
            let counterpartPubkey = object.counterpartPubkey(myPubkey: myPubkey)
            NotificationCenter.default.post(name: .ContactRelationShipDidUpserted, object: counterpartPubkey)
        }
    }

    /// Queries the friend request list, sorted by stateTime in descending order.
    /// Excludes records where I deleted the other party, and by default excludes records I blocked.
    /// - Parameter filterBlocked: true includes records I blocked (provided the person is already in contacts).
    public func applyList(excludeBlocked: Bool = true) -> [ContactApplyEntity] {
        // Find all data
        guard let data: [ContactRelationshipEntity] = try? database.getObjects(fromTable: currentTableName) else {
            return []
        }
        // key: the other party's pubkey
        // apply: records with state == .apply, regardless of sourceKey
        // other: records with state == .ok
        // removed: whether this record should be removed from the final result
        // If sourceKey is me and deleted == true or blocked == true, then removed = true
        // swiftlint:disable:next large_tuple
        var dict: [String: (apply: ContactRelationshipEntity?, other: ContactRelationshipEntity?, removed: Bool?)] = [:]

        for item in data {
            // The other party's pubkey
            let counterpartPubkey = item.counterpartPubkey(myPubkey: myPubkey)
            let temp = dict[counterpartPubkey]

            // If state is .apply and temp.apply doesn't exist, save it to apply
            // Ensures temp.apply is an .apply record
            if item.state == .apply && temp?.apply == nil {
                dict[counterpartPubkey] = (apply: item, other: temp?.other, removed: temp?.removed)
            } else {
                // Otherwise, save it to other
                dict[counterpartPubkey] = (apply: temp?.apply, other: item, removed: temp?.removed)
            }

            // If sourceKey is me and blocked == true,
            // then removed = true, marking this record for removal
            if item.sourceKey == myPubkey {
                /* If blocked and excludeBlocked == true, mark removed = true */
                // If I blocked the other party, mark removed = true
                if excludeBlocked, item.blocked == true {
                    dict[counterpartPubkey] = (apply: temp?.apply, other: temp?.other, removed: true)
                }
            }
        }
        let result: [ContactApplyEntity] = dict.compactMap {
            // Drop data where removed == true
            if $0.value.removed == true {
                return nil
            }
            // Drop data without apply
            if $0.value.apply == nil {
                return nil
            }
            let r = convertToApplyEntity(apply: $0.value.apply!, other: $0.value.other)
            // If I deleted the other party and we were once friends, remove this record
            if r.deleted == .fromMe && r.state == .added {
                return nil
            }
            return r
        }.sorted(by: { entity1, entity2 in
            if entity1.createdAt == entity2.createdAt {
                return entity1.pubkey > entity2.pubkey
            } else {
                return entity1.createdAt > entity2.createdAt
            }
        })
        return result
    }

    /// Queries the request list where sourceKey is me.
    public func myContactApplyList() -> [ContactRelationshipEntity] {
        let expr1 = ContactRelationshipEntity.Properties.sourceKey == myPubkey
        let data: [ContactRelationshipEntity]? = try? database.getObjects(
            fromTable: currentTableName,
            where: expr1
        )
        return data ?? []
    }

    /// Queries the block list.
    public func blockedList() -> [UserMetadataEntity] {
        let pubkeys: [String] = blockedList()
        let metadata = userMetadataOpr.find(pubkeys: pubkeys)

        var result: [UserMetadataEntity] = []
        for pubkey in pubkeys {
            if let entity = metadata.first(where: { $0.pubkey == pubkey }) {
                result.append(entity)
            } else {
                // If there's no data in metadata, return a new entity
                let entity = UserMetadataEntity(pubkey: pubkey)
                result.append(entity)
            }
        }
        return result
    }

    /// Queries my block list and returns the targetKeys.
    public func blockedList() -> [String] {
        // sourceKey == myPubkey
        let expr1 = ContactRelationshipEntity.Properties.sourceKey == myPubkey
        // blocked == true
        let expr2 = ContactRelationshipEntity.Properties.blocked == true

        let statementSelect = StatementSelect().select(ContactRelationshipEntity.Properties.targetKey)
        statementSelect.from(currentTableName)
        statementSelect.where(expr1 && expr2)
        statementSelect.order(by: ContactRelationshipEntity.Properties.blockedTime.order(.descending))

        if let data = try? database.getColumn(from: statementSelect) {
            let result = data.map { $0.stringValue }
            return result
        }
        return []
    }

    /// Queries all block records, including those where I blocked others or others blocked me.
    public func findBlockedRelations() -> [ContactRelationshipEntity] {
        let expr1 = ContactRelationshipEntity.Properties.blocked == true
        let data: [ContactRelationshipEntity]? = try? database.getObjects(
            fromTable: currentTableName,
            where: expr1
        )
        return data ?? []
    }

    /// Queries the relationship between the **current user** and **pubkey**.
    public func findRelationShip(to pubkey: String) -> ContactRelationshipEntity? {
        return find(sourceKey: myPubkey, targetKey: pubkey)
    }

    /// Queries the relationship between the current user and pubkey, converted to ``ContactApplyEntity``.
    /// - Parameter pubkey: The other user's public key.
    public func findApplyEntity(to pubkey: String) -> ContactApplyEntity? {
        let fromMe = find(sourceKey: myPubkey, targetKey: pubkey)
        let fromOther = find(sourceKey: pubkey, targetKey: myPubkey)
        if let fromMe, let fromOther, fromMe.state == .apply, fromOther.state == .apply {
            // If both are in apply state, take the one with the largest stateTime
            return convertToApplyEntity(apply: fromMe, other: fromOther)
        } else if let fromMe, fromMe.state == .apply {
            return convertToApplyEntity(apply: fromMe, other: fromOther)
        } else if let fromOther, fromOther.state == .apply {
            return convertToApplyEntity(apply: fromOther, other: fromMe)
        }
        return nil
    }

    public func find(sourceKey: String, targetKey: String) -> ContactRelationshipEntity? {
        let data: ContactRelationshipEntity? = try? database.getObject(
            fromTable: currentTableName,
            where: ContactRelationshipEntity.Properties.sourceKey == sourceKey && ContactRelationshipEntity.Properties.targetKey == targetKey
        )
        return data
    }

    /// Determines the relationship between the user and another person.
    public func getRelationship(with pubkey: String) -> UserRelationshipValue {
        let fromMe = find(sourceKey: myPubkey, targetKey: pubkey)
        let fromOther = find(sourceKey: pubkey, targetKey: myPubkey)

        var result: UserRelationshipValue = []
        if fromMe?.blocked == true {
            result.insert(.blockedFromMe)
            // return .blockedFromMe
        }
        // My friend / I deleted them / stranger
        // These three states are mutually exclusive
        if fromMe?.deleted == true {
            result.insert(.deletedFromMe)
        } else if fromMe?.state != nil, fromOther?.state != nil {
            // If both records exist, treat as my friend
            result.insert(.inMyContact)
        } else {
            result.insert(.stranger)
        }

        if fromOther?.blocked == true {
            result.insert(.blockedFromOther)
            // return .blockedFromOther
        }
        // Their friend / they deleted me
        // These two states are mutually exclusive
        if fromOther?.deleted == true {
            result.insert(.deletedFromOther)
            // return .deletedFromOther
        } else if fromMe?.state != nil, fromOther?.state != nil {
            // If both records exist, treat as their friend
            result.insert(.inOthersContact)
        }

        /// If the result contains both "my friend" and "their friend", the two are mutual friends
        if result.contains(.inMyContact) && result.contains(.inOthersContact) {
            result.insert(.friend)
        }

        // If result is empty, they are strangers
        if result.isEmpty {
            result.insert(.stranger)
        }
        return result
    }

    /// Checks whether we have a normal friend relationship.
    public func isFriend(pubkey: String) -> Bool {
        let relationship = ContactRelationshipOpr.shared.getRelationship(with: pubkey)
        if relationship.contains(.blockedFromOther) {
            // Blocked by the other party
            return false
        } else if relationship.contains(.deletedFromOther) {
            // Deleted by the other party
            return false
        } else if relationship.contains(.blockedFromMe) {
            // I blocked the other party
            return false
        } else if relationship.contains(.stranger) {
            // Stranger
            return false
        }
        return true
    }

    // MARK: Private Methods

    /// Converts two ``ContactRelationshipEntity`` values into a ``ContactApplyEntity``.
    /// - Parameters:
    ///   - apply: The request relationship entity.
    ///   - other: The confirmed relationship entity; may be `nil`.
    private func convertToApplyEntity(apply value1: ContactRelationshipEntity, other value2: ContactRelationshipEntity?) -> ContactApplyEntity {
        var apply: ContactRelationshipEntity = value1
        var other: ContactRelationshipEntity? = value2

        // When there are two request records, take the one with the largest stateTime
        if let value2, value2.state == .apply, value2.stateTime > value1.stateTime {
            apply = value2
            other = value1
        }

        // If other.state is .ok, one party accepted the request
        // If other.state is .apply, both parties sent requests, which is treated as both accepting
        // So as long as other.state is not nil, both parties have accepted the friend request
        var applyState: ContactApplyEntity.ApplyState = (other?.state != nil ? .added : .apply)
        // If my request time > the time the other party deleted me, state = .apply
        // Meaning I sent a new friend request after they deleted me, which needs their confirmation
        if let other, other.deleted == true, apply.state == .apply, apply.stateTime > other.deletedTime {
            applyState = .apply
        }
        // If the other party's request time > the time I deleted them, state = .apply
        if let other, other.state == .apply, apply.deleted == true, other.stateTime > apply.deletedTime {
            applyState = .apply
        }

        let applyPubkey = (apply.sourceKey == myPubkey ? apply.targetKey : apply.sourceKey)
        let applyDirection: ContactApplyEntity.Direction = (apply.sourceKey == myPubkey ? .fromMe : .fromOther)
        let applyType: ApplicationTypeName = (apply.type == .moss ? .moss : .nostr)
        var deleted: ContactApplyEntity.Deleted = .no
        if apply.sourceKey == myPubkey && apply.deleted == true {
            deleted = .fromMe
        } else if other?.sourceKey == myPubkey && other?.deleted == true {
            deleted = .fromMe
        } else if apply.sourceKey != myPubkey && apply.deleted == true {
            deleted = .fromOther
        } else if other?.sourceKey != myPubkey && other?.deleted == true {
            deleted = .fromOther
        }
        let applyEntity = ContactApplyEntity(pubkey: applyPubkey,
                                             state: applyState,
                                             text: apply.text,
                                             createdAt: apply.stateTime,
                                             updatedAt: other?.stateTime,
                                             direction: applyDirection,
                                             type: applyType,
                                             deleted: deleted)

        return applyEntity
    }
}
