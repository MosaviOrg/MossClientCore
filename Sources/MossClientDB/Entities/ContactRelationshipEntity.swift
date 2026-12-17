//
//  ContactRelationshipEntity.swift
//  MOSS
//

import Foundation
import MossKit
import WCDBSwift
import MossNostrKit

public final class ContactRelationshipEntity: TableCodable {
    public let sourceKey: String
    public let targetKey: String

    public var type: ApplicationTypeName? {
        get {
            guard let _type else {
                return nil
            }
            return ApplicationTypeName(rawValue: _type) ?? ApplicationTypeName.moss
        }
        set {
            _type = newValue?.rawValue
        }
    }
    private var _type: String?

    public var state: ContactRelationshipContent.State? {
        get {
            guard let _state else {
                return nil
            }
            return ContactRelationshipContent.State(rawValue: _state) ?? ContactRelationshipContent.State.apply
        }
        set {
            _state = newValue?.rawValue
        }
    }
    private var _state: String?

    public var text: String?
    /// Request time / reply time, maybe 0
    public var stateTime: Int64 = 0

    /// Whether sourceKey has deleted targetKey.
    public var deleted: Bool? = false
    public var deletedTime: Int64 = 0

    /// Whether sourceKey has blocked targetKey.
    public var blocked: Bool? = false
    public var blockedTime: Int64 = 0

    public enum CodingKeys: String, CodingTableKey {
        // swiftlint:disable:next nesting
        public typealias Root = ContactRelationshipEntity
        case sourceKey = "source_key"
        case targetKey = "target_key"
        case _type = "type"
        case _state = "state"
        case text
        case stateTime = "state_time"
        case deleted
        case deletedTime = "deleted_time"
        case blocked
        case blockedTime = "blocked_time"

        public static let objectRelationalMapping = TableBinding(CodingKeys.self) {
            BindColumnConstraint(stateTime, defaultTo: Int64(0))
            BindColumnConstraint(deletedTime, defaultTo: Int64(0))
            BindColumnConstraint(blockedTime, defaultTo: Int64(0))
        }
    }

    public init(
        sourceKey: String,
        targetKey: String,
        state: ContactRelationshipContent.State? = nil,
        text: String? = nil,
        stateTime: Int64? = nil,
        type: ApplicationTypeName,
        deleted: Bool? = false,
        deletedTime: Int64? = nil,
        blocked: Bool? = false,
        blockedTime: Int64? = nil
    ) {
        self.sourceKey = sourceKey
        self.targetKey = targetKey
        self.type = type
        self.state = state
        self.text = text
        self.stateTime = stateTime ?? 0
        self.deleted = deleted
        self.deletedTime = deletedTime ?? 0
        self.blocked = blocked
        self.blockedTime = blockedTime ?? 0
    }
}

extension ContactRelationshipEntity: CustomStringConvertible {
    public var description: String {
        var result = "ContactRelationshipEntity: \n"
        result += "sourceKey: \(sourceKey)\n"
        result += "targetKey: \(targetKey)\n"
        if let _state {
            result += "state: \(_state) \(stateTime)\n"
        }
        if let deleted {
            result += "deleted: \(deleted) \(deletedTime)\n"
        }
        if let blocked {
            result += "blocked: \(blocked) \(blockedTime)\n"
        }
        return result
    }
}

extension ContactRelationshipEntity {
    /// Public key of the other user in the relationship.
    public func counterpartPubkey(myPubkey: String) -> String {
        if sourceKey == myPubkey {
            return targetKey
        } else {
            return sourceKey
        }
    }
}
