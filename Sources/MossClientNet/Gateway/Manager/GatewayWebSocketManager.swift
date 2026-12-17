//
//  GatewayWebSocketManager.swift
//  MossClientNet
//

import Combine
import MossClientCore
import Foundation
import MossNostrKit

public enum GatewaySocketActionReason: String {
    case sdkStart
    case foreground
    case networkRecovered
    case socketError
    case callAction
    case logout
}

/// Connection controller inside GatewayEnvironment, responsible for connecting, reconnecting, and monitoring the state of the single Gateway WSS for the current login session.
final class GatewayWebSocketManager {
    /// Protects only the Manager's own lightweight state; do not access the socket while holding the lock, to avoid nesting with GatewayWebSocket.lock.
    let lock = NSRecursiveLock()

    /// The single Gateway WSS bound to the current Environment. The socket is never replaced during the connection controller's lifetime.
    let socket: GatewayWebSocket
    var socketStateListener: AnyCancellable?
    private let businessMessageCenter = GatewayBusinessMessageCenter()

    /// Network monitoring state owned by the current connection controller.
    var lastNetworkState: NetworkDetectiveState?

    /// Internal retry scheduling after Gateway WSS connection errors.
    let reconnectQueue = DispatchQueue(label: "com.moss.gatewayWebSocketManager.reconnect", qos: .utility)
    let maxReconnectAttempts = 30
    let reconnectRetryInterval: TimeInterval
    var consecutiveReconnectAttempts = 0
    var scheduledReconnectWorkItem: DispatchWorkItem?

    init(
        keyPair: KeyPair,
        url: URL,
        configuration: GatewayEnvironment.Configuration
    ) {
        reconnectRetryInterval = configuration.reconnectInterval
        socket = GatewayWebSocket(
            url: url,
            keyPair: keyPair,
            pingInterval: configuration.pingInterval
        )
    }

    func start(reason: GatewaySocketActionReason) {
        MSLogger.info(
            "🛜🛜🛜 NetworkEnvironment: GatewayWebSocketManager start reason: \(reason.rawValue)",
            category: .network
        )
        startLifecycleObservingIfNeeded()
        bindGatewaySocketState()
        businessMessageCenter.bind(socket)
    }

    func stop(reason: GatewaySocketActionReason) {
        stopLifecycleObserving()
        businessMessageCenter.unbind(socket)

        MSLogger.info(
            "🛜🛜🛜 NetworkEnvironment: GatewayWebSocketManager stop reason: \(reason.rawValue)",
            category: .network
        )
        socket.disconnect()
    }

    func connectIfNeeded(reason: GatewaySocketActionReason) {
        guard prepareConnectionActionIfNeeded(reason: reason, logAction: "connectIfNeeded") else {
            return
        }
        socket.connect()
    }

    func prepareConnectionActionIfNeeded(
        reason: GatewaySocketActionReason,
        logAction: String
    ) -> Bool {
        let state = socket.state
        switch state {
        case .connected, .connecting:
            return false
        case .unavailable:
            clearReconnectState()
            socket.disconnect()
            MSLogger.info(
                "🛜🛜🛜 NetworkEnvironment: GatewayWebSocketManager \(logAction) reset unavailable reason: \(reason.rawValue)",
                category: .network
            )
            return true
        case .notConnected, .error:
            MSLogger.info(
                "🛜🛜🛜 NetworkEnvironment: GatewayWebSocketManager \(logAction) reason: \(reason.rawValue)",
                category: .network
            )
            return true
        }
    }

    func clearReconnectState() {
        reconnectQueue.async { [weak self] in
            guard let self else { return }
            scheduledReconnectWorkItem?.cancel()
            scheduledReconnectWorkItem = nil
            consecutiveReconnectAttempts = 0
        }
    }
}
