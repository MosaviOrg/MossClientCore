//
//  GatewayWebSocket.swift
//  MossClientNet
//

import Combine
import MossClientCore
import Foundation
import MossNostrKit
import MossNostrKitRelay

public typealias GatewayWebSocketState = RelayWebSocketState

/// The client's single physical WebSocket connection, carrying both Nostr and business protocol messages.
///
/// The main file only defines shared state and public data streams; connection lifecycle, message routing, Ping, and delegate callbacks are each managed by extensions.
public final class GatewayWebSocket: NSObject, RelayWebSocketTransport {

    // MARK: - Publishers

    /// Current Gateway URL.
    public var url: URL {
        lock.lock()
        defer { lock.unlock() }
        return currentURL
    }
    public var state: GatewayWebSocketState {
        lock.lock()
        defer { lock.unlock() }
        return stateSubject.value
    }
    public var statePublisher: AnyPublisher<GatewayWebSocketState, Never> {
        stateSubject.eraseToAnyPublisher()
    }
    /// RelayWebSocketTransport only publishes Nostr JSON array messages to ExternalRelay.
    public var messagePublisher: AnyPublisher<URLSessionWebSocketTask.Message, Never> {
        nostrMessageSubject.eraseToAnyPublisher()
    }
    /// Publishes business JSON object messages, consumed separately by the business message center and the Call adapter layer.
    public var businessMessagePublisher: AnyPublisher<URLSessionWebSocketTask.Message, Never> {
        businessMessageSubject.eraseToAnyPublisher()
    }

    // MARK: - Shared State

    /// The following state is shared by the responsibility extensions of this type; access must go through the lock to ensure consistency.
    let keyPair: KeyPair
    let pingInterval: TimeInterval
    let session: URLSession = .shared
    /// Combine subscription callbacks may read state or send messages synchronously, so a recursive lock protects the consistency of the task, URL, and state.
    let lock = NSRecursiveLock()
    /// CurrentValueSubject lets a later-created Relay or CallGatewayClient immediately get the current connection state.
    let stateSubject = CurrentValueSubject<GatewayWebSocketState, Never>(.notConnected)
    let nostrMessageSubject = PassthroughSubject<URLSessionWebSocketTask.Message, Never>()
    let businessMessageSubject = PassthroughSubject<URLSessionWebSocketTask.Message, Never>()
    var currentURL: URL
    var webSocketTask: URLSessionWebSocketTask?
    /// Only the currently active task has a transport mode; it is regenerated from the configuration when a new task is created.
    var encryptionMode: GatewayWebSocketEncryptionMode?
    var pingTimer: DispatchSourceTimer?

    // MARK: - Lifecycle

    init(
        url: URL,
        keyPair: KeyPair,
        pingInterval: TimeInterval
    ) {
        self.currentURL = url
        self.keyPair = keyPair
        self.pingInterval = pingInterval
        super.init()
        MSLogger.info("🛜🛜🛜 NetworkEnvironment: GatewayWebSocket init url: \(url)", category: .network)
    }

    deinit {
        cancelPingTimer()
        webSocketTask?.cancel(with: .goingAway, reason: nil)
        MSLogger.info("🛜🛜🛜 NetworkEnvironment: GatewayWebSocket deinit", category: .network)
    }
}
