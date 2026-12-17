//
//  RelayEventConstants.swift
//  MossClientRelay
//

import Foundation
import MossClientDB

/// Fixed values defined by the relay event protocol.
public enum RelayEventConstants {
    public static let burnAfterReadLabel = "disappearing"
}

// MARK: - Settings

public extension SettingsEntityName {
    /// The common relay subscription cursor for events sent by the current user.
    static var sinceOfCommonSubSend = registerName("sinceOfCommonSubSend")

    /// The common relay subscription cursor for events received by the current user.
    static var sinceOfCommonSubReceive = registerName("sinceOfCommonSubReceive")
}

// MARK: - Notifications

public extension Notification.Name {
    /// Posted after a valid user metadata event has been processed.
    /// The notification's object is the `UserMetadata` fully decoded from the event.
    static let RelayUserMetadataDidUpdate = Notification.Name(
        "MossClientRelay.RelayUserMetadataDidUpdate"
    )
}
