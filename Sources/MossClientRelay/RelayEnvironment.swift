//
//  RelayEnvironment.swift
//  MossClientRelay
//

/// The relay-layer runtime environment provided by the client.
public enum RelayEnvironment {
    private(set) static var configuration: Configuration?
    private(set) static weak var bridgeDelegate: (any RelayEnvironmentBridgeDelegate)?

    /// Configures the runtime parameters used by the relay layer.
    public static func configure(configuration: Configuration) {
        self.configuration = configuration
    }

    /// Configures the bridge object that depends on host app capabilities.
    public static func configure(bridgeDelegate: any RelayEnvironmentBridgeDelegate) {
        self.bridgeDelegate = bridgeDelegate
    }
}
