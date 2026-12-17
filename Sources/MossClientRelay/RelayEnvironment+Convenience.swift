//
//  RelayEnvironment+Convenience.swift
//  MossClientRelay
//

import Foundation
import MossClientNet
import MossNostrKit
import MossNostrKitRelay

extension RelayEnvironment {
    // MARK: - Server Public Keys

    static func isVoiceCallMsgServerPubkey(_ pubkey: String) -> Bool {
        return pubkey == configuration?.voiceCallMsgServerPubkey
    }

    static func isServicePubkey(_ pubkey: String) -> Bool {
        return isVoiceCallMsgServerPubkey(pubkey)
    }

    public static var voiceCallMsgServerPubkey: String {
        return configuration?.voiceCallMsgServerPubkey ?? ""
    }

    // MARK: - Dense Fetch

    static var batchChatFetchLimit: Int {
        return configuration?.batchChatFetchLimit ?? 13
    }

    static var batchChatFetchConcurrentCount: Int {
        return configuration?.batchChatFetchConcurrentCount ?? 5
    }

    // MARK: - Burn After Read

    static var maxBARMessageExpiredTime: Int {
        return configuration?.maxBARMessageExpiredTime
            ?? 30 * 24 * 3600
    }

    // MARK: - Bridge Capabilities

    static func commonRelayPool() -> CommonRelayPool? {
        return RelayClient.commonRelayPool
    }

    static var currentKeyPair: KeyPair? {
        return RelayClient.config?.keyPair
    }

    static func prepareRelayRequest(url: URL, keyPair: KeyPair) -> URLRequest? {
        // Keep the fallback that returns the original request when no Relay Bridge is configured.
        guard bridgeDelegate != nil else {
            return nil
        }
        return GatewayAuth.signRequest(
            urlRequest: URLRequest(url: url),
            keyPair: keyPair
        )
    }

    static var currentTimestamp: Int64 {
        return bridgeDelegate?.relayEnvironmentCurrentTimestamp
            ?? Int64(Date().timeIntervalSince1970)
    }

    static var eventFetchMode: RelayEventFetchMode {
        return bridgeDelegate?.relayEnvironmentEventFetchMode ?? .relay
    }
}
