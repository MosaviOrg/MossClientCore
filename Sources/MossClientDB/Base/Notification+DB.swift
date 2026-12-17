//
//  Notification+DB.swift
//  MOSS
//

import Foundation
import MossKit

extension Notification.Name {
    /// Posted when a ``UserMetadataEntity`` is written to the database.
    /// - object: The user's public key.
    public static var UserMetadataEntityDidUpserted: Notification.Name {
        return Notification.Name("UserMetadataEntityDidUpserted")
    }

    /// Posted when a ``ContactRelationshipEntity`` is written to the database.
    /// - object: The user's public key; may be `nil`.
    public static var ContactRelationShipDidUpserted: Notification.Name {
        return Notification.Name("ContactRelationShipDidUpserted")
    }

    /// Posted when a ``ContactEntity`` is written to the database.
    /// - object: The user's public key; may be `nil`.
    public static var ContactDidUpserted: Notification.Name {
        return Notification.Name("ContactDidUpserted")
    }

    /// Posted when a ``MessageEntity`` is written to the database.
    /// - object: The message entity.
    public static var NewMessageDidReceived: Notification.Name {
        return Notification.Name("NewMessageDidReceived")
    }

    /// Posted when a ``MessageEntity`` is updated in the database.
    /// - object: The entity ID.
    public static var MessageDidUpdated: Notification.Name {
        return Notification.Name("MessageDidUpdated")
    }

    /// Posted when a ``MessageEntity`` is deleted from the database.
    /// - object: The entity ID.
    public static var MessageDidDeleted: Notification.Name {
        return Notification.Name("MessageDidDeleted")
    }

    /// Posted when a ``ChatEntity`` is written to the database.
    /// - object: The chat ID; may be `nil`. It is `nil` when a chat is added or deleted.
    public static var ChatDidUpserted: Notification.Name {
        return Notification.Name("ChatDidUpserted")
    }

    /// Posted when a ``ChatMetadataEntity`` is written to the database.
    /// - object: The chat ID.
    public static var ChatMetadataDidUpserted: Notification.Name {
        return Notification.Name("ChatMetadataDidUpserted")
    }

    /// Posted when a ``GroupMetadataEntity`` is written to the database.
    /// - object: The group ID.
    public static var GroupMetadataEntityDidUpserted: Notification.Name {
        return Notification.Name("GroupMetadataEntityDidUpserted")
    }

    /// Posted when a ``GroupMemberEntity`` is written to the database.
    /// - object: The group ID.
    public static var GroupMemberDidUpserted: Notification.Name {
        return Notification.Name("GroupMemberDidUpserted")
    }

    /// Posted when a ``ChannelMetadataEntity`` is written to the database.
    /// - object: The channel ID.
    public static var ChannelMetadataEntityDidUpserted: Notification.Name {
        return Notification.Name("ChannelMetadataEntityDidUpserted")
    }

    /// Posted when a ``ChannelMemberEntity`` is written to the database.
    /// - object: The channel ID.
    public static var ChannelMemberDidUpserted: Notification.Name {
        return Notification.Name("ChannelMemberDidUpserted")
    }
}
