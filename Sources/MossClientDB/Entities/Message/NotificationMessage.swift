//
//  NotificationMessage.swift
//  MOSS
//

import Foundation
import MossKit

/// Content of a notification message.
public enum NotificationMessage: Codable {
    /// Generic notification that provides its display body directly.
    case plaintext(info: PlaintextInfo)
    /// Group created.
    case create(info: CreateInfo)
    /// Group renamed.
    case rename(info: RenameInfo)
    /// Group members added.
    case add(info: AddInfo)
    /// Group members removed.
    case remove(info: RemoveInfo)
    /// Group member left.
    case leave(info: LeaveInfo)
    /// Group dissolved.
    case disbanded(info: DisbandedInfo)
    /// I joined the group.
    case join(info: JoinInfo)
    /// Admins added.
    case addAdmin(info: AddAdminInfo)
    /// Admins removed.
    case removeAdmin(info: RemoveAdminInfo)
    /// Group ownership transferred.
    case changeOwner(info: ChangeOwnerInfo)
    /// Channel created.
    case channelCreated(info: ChannelCreatedInfo)
    /// Members invited to join the channel immediately.
    case channelInviteesJoined(info: ChannelInviteesJoinedInfo)
    /// Joined the channel publicly via the preview page.
    case channelPreviewJoined(info: ChannelPreviewJoinedInfo)
    /// Joined the channel hidden via the preview page.
    case channelPreviewJoinedAnon(info: ChannelPreviewJoinedAnonInfo)
    /// Hint shown to the user after joining the channel hidden via the preview page.
    case channelPreviewJoinedAnonymouslySelf(info: EmptyInfo)
    /// Channel members removed.
    case channelMemberRemoved(info: ChannelMemberRemovedInfo)
    /// Hint shown to the current user after being removed from the channel.
    case channelMemberRemovedSelf(info: EmptyInfo)
    /// Channel name changed.
    case channelNameChanged(info: ChannelNameChangedInfo)
    /// Channel description changed.
    case channelDescChanged(info: ChannelDescChangedInfo)
    /// Left the channel.
    case channelMemberLeft(info: ChannelMemberLeftInfo)
    /// Channel admins added.
    case channelAdminAdded(info: ChannelAdminAddedInfo)
    /// Channel admins removed.
    case channelAdminRemoved(info: ChannelAdminRemovedInfo)
    /// Channel ownership transferred.
    case channelOwnerTransferred(info: ChannelOwnerTransferredInfo)
    /// Channel mute-all enabled.
    case channelMuteAllEnabled(info: ChannelMuteAllEnabledInfo)
    /// Channel mute-all disabled.
    case channelMuteAllDisabled(info: ChannelMuteAllDisabledInfo)
    /// Channel dissolved.
    case channelDissolved(info: ChannelDissolvedInfo)

    private enum CodingKeys: String, CodingKey {
        case type
        case info
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let type = try container.decode(TypeOfNotificationMessage.self, forKey: .type)

        switch type {
        case .plaintext: self = .plaintext(info: try Self.decodeInfo(PlaintextInfo.self, from: container))
        case .create: self = .create(info: try Self.decodeInfo(CreateInfo.self, from: container))
        case .rename: self = .rename(info: try Self.decodeInfo(RenameInfo.self, from: container))
        case .add: self = .add(info: try Self.decodeInfo(AddInfo.self, from: container))
        case .remove: self = .remove(info: try Self.decodeInfo(RemoveInfo.self, from: container))
        case .leave: self = .leave(info: try Self.decodeInfo(LeaveInfo.self, from: container))
        case .disbanded: self = .disbanded(info: try Self.decodeInfo(DisbandedInfo.self, from: container))
        case .join: self = .join(info: try Self.decodeInfo(JoinInfo.self, from: container))
        case .addAdmin: self = .addAdmin(info: try Self.decodeInfo(AddAdminInfo.self, from: container))
        case .removeAdmin: self = .removeAdmin(info: try Self.decodeInfo(RemoveAdminInfo.self, from: container))
        case .changeOwner: self = .changeOwner(info: try Self.decodeInfo(ChangeOwnerInfo.self, from: container))
        case .channelCreated:
            self = .channelCreated(info: try Self.decodeInfo(ChannelCreatedInfo.self, from: container))
        case .channelInviteesJoined:
            self = .channelInviteesJoined(info: try Self.decodeInfo(ChannelInviteesJoinedInfo.self, from: container))
        case .channelPreviewJoined:
            self = .channelPreviewJoined(info: try Self.decodeInfo(ChannelPreviewJoinedInfo.self, from: container))
        case .channelPreviewJoinedAnon:
            self = .channelPreviewJoinedAnon(
                info: try Self.decodeInfo(ChannelPreviewJoinedAnonInfo.self, from: container)
            )
        case .channelPreviewJoinedAnonymouslySelf:
            self = .channelPreviewJoinedAnonymouslySelf(info: try Self.decodeEmptyInfo(from: container))
        case .channelMemberRemoved:
            self = .channelMemberRemoved(info: try Self.decodeInfo(ChannelMemberRemovedInfo.self, from: container))
        case .channelMemberRemovedSelf:
            self = .channelMemberRemovedSelf(info: try Self.decodeEmptyInfo(from: container))
        case .channelNameChanged:
            self = .channelNameChanged(info: try Self.decodeInfo(ChannelNameChangedInfo.self, from: container))
        case .channelDescChanged:
            self = .channelDescChanged(info: try Self.decodeInfo(ChannelDescChangedInfo.self, from: container))
        case .channelMemberLeft:
            self = .channelMemberLeft(info: try Self.decodeInfo(ChannelMemberLeftInfo.self, from: container))
        case .channelAdminAdded:
            self = .channelAdminAdded(info: try Self.decodeInfo(ChannelAdminAddedInfo.self, from: container))
        case .channelAdminRemoved:
            self = .channelAdminRemoved(info: try Self.decodeInfo(ChannelAdminRemovedInfo.self, from: container))
        case .channelOwnerTransferred:
            self = .channelOwnerTransferred(
                info: try Self.decodeInfo(ChannelOwnerTransferredInfo.self, from: container)
            )
        case .channelMuteAllEnabled:
            self = .channelMuteAllEnabled(info: try Self.decodeInfo(ChannelMuteAllEnabledInfo.self, from: container))
        case .channelMuteAllDisabled:
            self = .channelMuteAllDisabled(info: try Self.decodeInfo(ChannelMuteAllDisabledInfo.self, from: container))
        case .channelDissolved:
            self = .channelDissolved(info: try Self.decodeInfo(ChannelDissolvedInfo.self, from: container))
        }
    }

    private static func decodeInfo<Info: Decodable>(
        _ type: Info.Type,
        from container: KeyedDecodingContainer<CodingKeys>
    ) throws -> Info {
        // Notification messages always parse business data from the info field.
        try container.decode(type, forKey: .info)
    }

    private static func decodeEmptyInfo(
        from container: KeyedDecodingContainer<CodingKeys>
    ) throws -> EmptyInfo {
        // Supports legacy empty notifications that lack the info field.
        try container.decodeIfPresent(EmptyInfo.self, forKey: .info) ?? EmptyInfo()
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case let .plaintext(info): try encode(info, type: .plaintext, to: &container)
        case let .create(info): try encode(info, type: .create, to: &container)
        case let .rename(info): try encode(info, type: .rename, to: &container)
        case let .add(info): try encode(info, type: .add, to: &container)
        case let .remove(info): try encode(info, type: .remove, to: &container)
        case let .leave(info): try encode(info, type: .leave, to: &container)
        case let .disbanded(info): try encode(info, type: .disbanded, to: &container)
        case let .join(info): try encode(info, type: .join, to: &container)
        case let .addAdmin(info): try encode(info, type: .addAdmin, to: &container)
        case let .removeAdmin(info): try encode(info, type: .removeAdmin, to: &container)
        case let .changeOwner(info): try encode(info, type: .changeOwner, to: &container)
        case let .channelCreated(info): try encode(info, type: .channelCreated, to: &container)
        case let .channelInviteesJoined(info): try encode(info, type: .channelInviteesJoined, to: &container)
        case let .channelPreviewJoined(info): try encode(info, type: .channelPreviewJoined, to: &container)
        case let .channelPreviewJoinedAnon(info): try encode(info, type: .channelPreviewJoinedAnon, to: &container)
        case let .channelPreviewJoinedAnonymouslySelf(info):
            try encode(info, type: .channelPreviewJoinedAnonymouslySelf, to: &container)
        case let .channelMemberRemoved(info): try encode(info, type: .channelMemberRemoved, to: &container)
        case let .channelMemberRemovedSelf(info): try encode(info, type: .channelMemberRemovedSelf, to: &container)
        case let .channelNameChanged(info): try encode(info, type: .channelNameChanged, to: &container)
        case let .channelDescChanged(info): try encode(info, type: .channelDescChanged, to: &container)
        case let .channelMemberLeft(info): try encode(info, type: .channelMemberLeft, to: &container)
        case let .channelAdminAdded(info): try encode(info, type: .channelAdminAdded, to: &container)
        case let .channelAdminRemoved(info): try encode(info, type: .channelAdminRemoved, to: &container)
        case let .channelOwnerTransferred(info): try encode(info, type: .channelOwnerTransferred, to: &container)
        case let .channelMuteAllEnabled(info): try encode(info, type: .channelMuteAllEnabled, to: &container)
        case let .channelMuteAllDisabled(info): try encode(info, type: .channelMuteAllDisabled, to: &container)
        case let .channelDissolved(info): try encode(info, type: .channelDissolved, to: &container)
        }
    }

    private func encode<Info: Encodable>(
        _ info: Info,
        type: TypeOfNotificationMessage,
        to container: inout KeyedEncodingContainer<CodingKeys>
    ) throws {
        // Notification messages always encode the type and business data here, avoiding duplicated encoding logic in each case.
        try container.encode(type, forKey: .type)
        try container.encode(info, forKey: .info)
    }
}

public enum TypeOfNotificationMessage: String, Codable {
    /// Generic notification that provides its display body directly.
    case plaintext
    /// Group created.
    case create
    /// Group renamed.
    case rename
    /// Group members added.
    case add
    /// Group members removed.
    case remove
    /// Group member left.
    case leave
    /// Group dissolved.
    case disbanded
    /// New members invited.
    case join
    /// Admins added.
    case addAdmin
    /// Admins removed.
    case removeAdmin
    /// Group ownership transferred.
    case changeOwner
    /// Channel created.
    case channelCreated
    /// Members invited to join the channel immediately.
    case channelInviteesJoined
    /// Joined the channel publicly via the preview page.
    case channelPreviewJoined
    /// Joined the channel hidden via the preview page.
    case channelPreviewJoinedAnon
    /// Hint shown to the user after joining the channel hidden via the preview page.
    case channelPreviewJoinedAnonymouslySelf
    /// Channel members removed.
    case channelMemberRemoved
    /// Hint shown to the current user after being removed from the channel.
    case channelMemberRemovedSelf
    /// Channel name changed.
    case channelNameChanged
    /// Channel description changed.
    case channelDescChanged
    /// Left the channel.
    case channelMemberLeft
    /// Channel admins added.
    case channelAdminAdded
    /// Channel admins removed.
    case channelAdminRemoved
    /// Channel ownership transferred.
    case channelOwnerTransferred
    /// Channel mute-all enabled.
    case channelMuteAllEnabled
    /// Channel mute-all disabled.
    case channelMuteAllDisabled
    /// Channel dissolved.
    case channelDissolved
}
