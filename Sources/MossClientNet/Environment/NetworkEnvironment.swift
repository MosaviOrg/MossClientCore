//
//  NetworkEnvironment.swift
//  MossClientNet
//

import Foundation
import MossNostrKit
import Moya

/// Interface through which the base networking layer requests dynamic configuration from the host and forwards events.
public protocol NetworkEnvironmentDelegate: AnyObject {
    /// Returns whether the host currently enables API Body encryption.
    var networkEnvironmentApiEncryptEnabled: Bool { get }

    /// Returns the KeyPair of the host's currently logged-in account; returns nil when not logged in. Read dynamically on each use.
    var currentKeyPair: KeyPair? { get }

    /// Returns the User-Agent used for the current request. Read dynamically on each signing.
    var userAgent: String { get }

    /// Returns the current App's device identifier. Read dynamically on each signing.
    var deviceID: String { get }

    // MARK: - Endpoint

    /// Returns the Base URL of the business API and resources.
    var baseURL: String { get }

    /// Returns the call service URL.
    var chatCallURL: String { get }

    /// Returns the default list of Relay URLs.
    var defaultRelayURLs: [String] { get }

    // MARK: - Credential

    /// Returns the API Token used for Gateway signing. Read dynamically on each signing.
    var apiKey: String { get }

    /// Returns the hexadecimal salt used for file encryption key derivation; returns nil if not provided. Read dynamically each time a file is prepared.
    var encryptedFileSalt: String? { get }
}

/// Host configuration entry point for the base networking layer.
public enum NetworkEnvironment {
    public struct Configuration {
        /// Host plugins that run after the sorting, encryption, signing, and Trace plugins.
        public let additionalPlugins: [PluginType]

        public init(additionalPlugins: [PluginType] = []) {
            self.additionalPlugins = additionalPlugins
        }
    }

    private(set) static weak var delegate: (any NetworkEnvironmentDelegate)?
    private(set) static var configuration: Configuration?
    private(set) static var provider: MoyaProvider<MossApiTarget>?

    /// Binds host capabilities before environment configuration, without creating the request Provider early.
    public static func setDelegate(_ delegate: any NetworkEnvironmentDelegate) {
        self.delegate = delegate
    }

    public static func configure(
        delegate: any NetworkEnvironmentDelegate,
        configuration: Configuration = .init()
    ) {
        setDelegate(delegate)
        self.configuration = configuration
        provider = MoyaProvider<MossApiTarget>(
            plugins: [
                SortBodyPlugin(),
                EncryptBodyPlugin(),
                AuthPlugin(),
                TracePlugin()
            ] + configuration.additionalPlugins
        )
    }

    static var requiredDelegate: any NetworkEnvironmentDelegate {
        guard let delegate else {
            preconditionFailure("Network environment delegate is not configured")
        }
        return delegate
    }

    static var baseURL: URL {
        return URL(string: NetworkTool.baseUrl)!
    }


    static var apiEncryptEnabled: Bool {
        guard let delegate else {
            preconditionFailure("Network environment delegate is not configured")
        }
        return delegate.networkEnvironmentApiEncryptEnabled
    }

    static var currentPubkey: String? {
        delegate?.currentKeyPair?.publicKeyHex
    }

    static func authorize(_ request: URLRequest) throws -> URLRequest {
        guard let delegate else {
            throw NetworkEnvironmentError.missingConfiguration
        }
        guard let keyPair = delegate.currentKeyPair else {
            throw EncryptedMessageError.missingKeyPair
        }
        return GatewayAuth.signRequest(urlRequest: request, keyPair: keyPair)
    }

    static func requiredProvider() throws -> MoyaProvider<MossApiTarget> {
        guard let provider else {
            throw NetworkEnvironmentError.missingConfiguration
        }
        return provider
    }
}

enum NetworkEnvironmentError: LocalizedError {
    case missingConfiguration

    var errorDescription: String? {
        "Network environment is not configured"
    }
}
