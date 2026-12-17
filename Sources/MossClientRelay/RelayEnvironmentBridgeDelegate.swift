//
//  RelayEnvironmentBridgeDelegate.swift
//  MossClientRelay
//

/// Provides the relay layer with runtime capabilities owned by the host app.
public protocol RelayEnvironmentBridgeDelegate: AnyObject {
    // MARK: - Runtime State

    /// Returns the current event timestamp in seconds.
    var relayEnvironmentCurrentTimestamp: Int64 { get }

    /// Returns the event fetch mode selected by the host app.
    var relayEnvironmentEventFetchMode: RelayEventFetchMode { get }
}
