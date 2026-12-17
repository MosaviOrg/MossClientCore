//
//  GatewayEnvironment.swift
//  MossClientNet
//

import Combine
import MossClientCore
import Foundation
import MossKit
import MossNostrKit

enum GatewayEnvironmentError: Error {
    case missingConfiguration
    case invalidGatewayURL
}

/// The current user's Gateway runtime environment and the single entry point for external modules to access the shared Gateway.
///
/// GatewayWebSocketManager exists only as the connection controller inside the Environment.
/// Relay reads the shared connection through GatewayEnvironment.current, and the host wires the same connection into modules such as Call.
public final class GatewayEnvironment {
    public struct Configuration {
        let pingInterval: TimeInterval
        let reconnectInterval: TimeInterval

        public init(
            pingInterval: TimeInterval,
            reconnectInterval: TimeInterval
        ) {
            self.pingInterval = pingInterval
            self.reconnectInterval = reconnectInterval
        }
    }

    private static weak var currentEnvironment: GatewayEnvironment?
    private static var configuration: Configuration?

    public static var current: GatewayEnvironment? {
        currentEnvironment
    }

    private let gatewayManager: GatewayWebSocketManager

    public var gatewayWebSocket: GatewayWebSocket {
        gatewayManager.socket
    }

    /// Stream of the current Gateway connection state. The business layer subscribes through the Environment to avoid depending on the internal connection controller.
    public var connectionStatePublisher: AnyPublisher<GatewayWebSocketState, Never> {
        gatewayWebSocket.statePublisher
    }

    public static func configure(configuration: Configuration) {
        self.configuration = configuration
    }

    public init(keyPair: KeyPair) throws {
        guard let configuration = Self.configuration else {
            throw GatewayEnvironmentError.missingConfiguration
        }
        guard let url = NetworkTool.gatewayWebSocketURL else {
            throw GatewayEnvironmentError.invalidGatewayURL
        }

        gatewayManager = GatewayWebSocketManager(
            keyPair: keyPair,
            url: url,
            configuration: configuration
        )
        Self.currentEnvironment = self
    }

    public func start(reason: GatewaySocketActionReason) {
        gatewayManager.start(reason: reason)
    }

    public func connectIfNeeded(reason: GatewaySocketActionReason) {
        gatewayManager.connectIfNeeded(reason: reason)
    }

    public func stop(reason: GatewaySocketActionReason) {
        gatewayManager.stop(reason: reason)
        if Self.currentEnvironment === self {
            Self.currentEnvironment = nil
        }
    }

    static func diagnoseDomain(_ domain: String) {
        GatewayDomainDiagnostics.throttler.throttle {
            GatewayDomainDiagnostics.queue.async {
                DomainResolver.resolve(domain: domain) { ips in
                    MSLogger.info(
                        "🛜🛜🛜 NetworkEnvironment: Gateway domain diagnostics: domain=\(domain), ips=\(ips)",
                        category: .network
                    )
                }
            }
        }
    }
}

// MARK: - Domain Diagnostics

private enum GatewayDomainDiagnostics {
    static let queue = DispatchQueue(
        label: "com.moss.gateway.domain-resolver",
        qos: .utility
    )
    static let throttler = Throttler(interval: 60.0)
}
