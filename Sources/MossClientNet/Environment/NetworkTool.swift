//
//  NetworkTool.swift
//  MossClientNet
//

import Foundation

public struct NetworkTool {
    public static var baseUrl: String {
        return NetworkEnvironment.requiredDelegate.baseURL
    }

    public static var chatCallUrl: String {
        return NetworkEnvironment.requiredDelegate.chatCallURL
    }

    /// Gateway always uses the `/ws` path of the current API domain.
    public static var gatewayWebSocketUrl: String {
        guard var components = URLComponents(string: baseUrl) else {
            return ""
        }
        components.scheme = components.scheme == "http" ? "ws" : "wss"
        components.path = "/ws"
        return components.url?.absoluteString ?? ""
    }

    public static var gatewayWebSocketURL: URL? {
        return URL(string: gatewayWebSocketUrl)
    }

    public static var defaultRelayUrls: [String] {
        return NetworkEnvironment.requiredDelegate.defaultRelayURLs
    }
}
