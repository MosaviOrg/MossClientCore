//
//  RelayClientConfig.swift
//  MossClientRelay
//

import Foundation
import MossNostrKit

/// RelayClient configuration.
public class RelayClientConfig: NSObject {

    /// Creates a new configuration.
    /// - Returns: A newly created ``RelayClientConfig``.
    public static func config() -> RelayClientConfig {
        return RelayClientConfig()
    }

    public private(set) var keyPair: KeyPair?

    /// Whether to start the configuration subscription.
    public var startConfigSub: Bool = true
    /// Whether to start the event subscription.
    public var startSub: Bool = true
    /// Whether to start the event handlers.
    public var startHandler: Bool = true
}

extension RelayClientConfig {

    public func with(keyPair: KeyPair) -> Self {
        self.keyPair = keyPair
        return self
    }

    public func with(
        startConfigSub: Bool = true,
        startSub: Bool = true,
        startHandler: Bool = true
    ) -> Self {
        self.startConfigSub = startConfigSub
        self.startSub = startSub
        self.startHandler = startHandler
        return self
    }

    public func reset() {
        self.keyPair = nil
        self.startConfigSub = true
        self.startSub = true
        self.startHandler = true
    }
}
