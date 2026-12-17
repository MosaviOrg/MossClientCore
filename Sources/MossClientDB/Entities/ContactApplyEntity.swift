//
//  ContactApplyEntity.swift
//  MOSS
//

import Foundation
import MossKit
import WCDBSwift

public final class ContactApplyEntity: TableCodable {
    public enum ApplyState: String {
        // Pending
        case apply
        // Accepted
        case added = "ok"
    }
    public enum Direction: Int {
        // Request sent by me to add someone else
        case fromMe = 1
        // Request sent by someone else to add me
        case fromOther = 2
    }

    public enum Deleted: Int {
        /// Not deleted.
        case no = 0
        /// I deleted the other user.
        case fromMe = 1
        /// I was deleted by the other user.
        case fromOther = 2
    }

    public let pubkey: String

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

    public var state: ApplyState? {
        get {
            guard let _state else {
                return nil
            }
            return ApplyState(rawValue: _state) ?? ApplyState.apply
        }
        set {
            _state = newValue?.rawValue
        }
    }
    private var _state: String?

    public var text: String?
    /// Request time, maybe 0
    public var createdAt: Int64 = 0
    /// Reply time, maybe 0
    public var updatedAt: Int64 = 0

    public var direction: Direction? {
        get {
            guard let _direction else {
                return nil
            }
            return Direction(rawValue: _direction) ?? Direction.fromMe
        }
        set {
            _direction = newValue?.rawValue
        }
    }
    private var _direction: Int?

    public var _deleted: Int? = Deleted.no.rawValue
    public var deleted: Deleted {
        get {
            guard let _deleted else {
                return Deleted.no
            }
            return Deleted(rawValue: _deleted) ?? .no
        }
        set {
            _deleted = newValue.rawValue
        }
    }

    public enum CodingKeys: String, CodingTableKey {
        // swiftlint:disable:next nesting
        public typealias Root = ContactApplyEntity
        case pubkey
        case _type = "type"
        case _state = "state"
        case text = "content"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
        case _direction = "direction"
        case _deleted = "deleted"

        public static let objectRelationalMapping = TableBinding(CodingKeys.self) {
            BindColumnConstraint(pubkey, isPrimary: true)
            BindColumnConstraint(createdAt, defaultTo: Int64(0))
            BindColumnConstraint(updatedAt, defaultTo: Int64(0))
            BindColumnConstraint(_deleted, defaultTo: Int64(0))
        }
    }

    public init(
        pubkey: String,
        state: ContactApplyEntity.ApplyState,
        text: String? = nil,
        createdAt: Int64? = nil,
        updatedAt: Int64? = nil,
        direction: ContactApplyEntity.Direction,
        type: ApplicationTypeName,
        deleted: ContactApplyEntity.Deleted? = nil
    ) {
        self.pubkey = pubkey
        self.createdAt = createdAt ?? 0
        self.updatedAt = updatedAt ?? 0
        self.type = type
        self.state = state
        self.text = text
        self.direction = direction
        if let deleted = deleted {
            self._deleted = deleted.rawValue
        }
    }
}

extension ContactApplyEntity: CustomStringConvertible {
    public var description: String {
        var result = "ContactApplyEntity: \n"
        result += "pubkey: \(pubkey)\n"
        if let _state {
            result += "state: \(_state)\n"
        }
        return result
    }
}
