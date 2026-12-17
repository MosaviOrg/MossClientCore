//
//  RelayClient.swift
//  MossClientRelay
//

import Foundation
import MossClientCore
import MossNostrKit

/// Manages relay connections, subscriptions, and event handling in one place.
public class RelayClient: NSObject {

    // MARK: - Configuration

    public private(set) static var config: RelayClientConfig?

    /// Configures and starts the relay client.
    public class func startWithConfig(_ config: RelayClientConfig) {
        self.config = config
        start()
    }

    /// Saves the configuration only, without starting the relay client.
    public class func config(_ config: RelayClientConfig) {
        self.config = config
    }

    // MARK: - Lifecycle

    /// Starts the relay client with the saved configuration.
    public class func start() {
        guard let config else {
            return
        }

        do {
            try configCommonRelayPool()
        } catch {
            MSLogger.error("RelayClient configCommonRelayPool error: \(error)", category: .relay)
            return
        }

        // Prepare subscriptions and event handlers before the host app connects the transport channel.
        if config.startConfigSub {
            configureCommonSubscriber()
        }
        if config.startHandler {
            startRelayEventHandler()
        }
        if config.startSub {
            startSubscribeEvent()
        }
    }

    /// Cleans up the current relay session.
    public class func end() {
        config?.reset()
        clearCommonRelayPool()
        commonSubscriber = nil
        channelAggregateSubscriber = nil
        relayEventHandlerManager = nil
    }

    // MARK: - Public Entry Points

    /// Restarts the base event subscriptions.
    public static func reSubscribeEvent() {
        startSubscribeEvent()
    }
}

// MARK: - Private Implementation

private extension RelayClient {
    static var keyPair: KeyPair? {
        return config?.keyPair
    }

    static var relayEventHandlerManager: RelayEventHandlerManager?
    static var commonSubscriber: CommonSubscriber?
    static var channelAggregateSubscriber: ChannelAggregateSubscriber?

    static func startRelayEventHandler() {
        guard let keypair = keyPair else {
            return
        }
        relayEventHandlerManager = RelayEventHandlerManager(keyPair: keypair)
        relayEventHandlerManager?.startHandler()
    }

    static func configureCommonSubscriber() {
        commonSubscriber = CommonSubscriber()
        channelAggregateSubscriber = ChannelAggregateSubscriber()

        if commonRelayPool.isEmpty { return }
        if let relayPool = commonRelayPool.relayPool {
            commonSubscriber?.config(relayPool: relayPool)
            channelAggregateSubscriber?.config(relayPool: relayPool)
        }
    }

    static func startSubscribeEvent() {
        guard let keypair = keyPair else {
            return
        }
        guard let commonSubscriber else {
            return
        }

        let pubkey = keypair.publicKeyHex

        // Subscribe to the base real-time event stream.
        try? commonSubscriber.subSendEvent(myPubkey: pubkey)
        try? commonSubscriber.subReceiveEvent(myPubkey: pubkey)
        try? commonSubscriber.subDirectMessage(myPubkey: pubkey)
        try? commonSubscriber.subGroup(myPubkey: pubkey)

        // Subscribe to channel aggregate events.
        try? channelAggregateSubscriber?.subChannel()
    }
}
