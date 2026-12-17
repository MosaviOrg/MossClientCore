//
//  RelayClient+RelayPool.swift
//  MossClientRelay
//

import Combine
import MossClientCore
import Foundation
import MossClientNet
import MossNostrKit
import MossNostrKitRelay

// MARK: - Gateway Common Relay Pool

extension RelayClient {
    static var commonRelayPool = makeCommonRelayPool()

    static func configCommonRelayPool() throws {
        guard commonRelayPool.isEmpty else { return }
        guard let transport = GatewayEnvironment.current?.gatewayWebSocket else {
            throw CommonRelayPoolError.missingGatewayEnvironment
        }
        try commonRelayPool.connectExternalRelay(transport: transport)
    }

    static func clearCommonRelayPool() {
        commonRelayPool = makeCommonRelayPool()
    }
}

// MARK: - Relay Pool Access

extension RelayClient {
    public static var relayPool: (any RelayPoolProtocol)? {
        return commonRelayPool.relayPool
    }

    public static var relayStateChanged: AnyPublisher<any RelayProtocol, Never> {
        return commonRelayPool.relayStateChanged.eraseToAnyPublisher()
    }

    public static func connectRelayPool(urls: [URL]) {
        do {
            try commonRelayPool.connectRelayPool(urls: urls)
        } catch {
            MSLogger.error("RelayClient connectRelayPool error: \(error)", category: .relay)
        }
    }

    public static func addRelay(with urls: [URL]) {
        do {
            try commonRelayPool.addRelay(with: urls)
        } catch {
            MSLogger.error("RelayClient addRelay error: \(error)", category: .relay)
        }
    }

    public static func removeAllRelays() {
        commonRelayPool.removeAllRelays()
    }

    public static func removeRelay(with urls: [URL]) {
        commonRelayPool.removeRelay(with: urls)
    }
}

// MARK: - Private Helpers

private extension RelayClient {
    static func makeCommonRelayPool() -> CommonRelayPool {
        CommonRelayPool(
            configuration: CommonRelayPoolConfiguration(
                requestPreparer: { url in
                    let request = URLRequest(url: url)
                    guard let keyPair = RelayClient.config?.keyPair else {
                        return request
                    }
                    return RelayEnvironment.prepareRelayRequest(
                        url: url,
                        keyPair: keyPair
                    ) ?? request
                }
            )
        )
    }
}
