//
//  AppNetworkListener.swift
//  MossClientCore
//

import Foundation
import Reachability

public protocol AppNetworkListenerDelegate: AnyObject {
    func networkStatusDidChange(_ status: AppNetworkListener.Status)
}

/// Observes changes in the app's network connectivity.
public final class AppNetworkListener {
    public enum Status: String {
        case wifi
        case cellular
        case unavailable
    }

    private var delegates = NSHashTable<AnyObject>.weakObjects()
    private let reachability = try? Reachability()

    public static var shared = AppNetworkListener()

    public init() {
        subscribe()
    }

    deinit {
        unsubscribe()
    }

    public func addDelegate(_ delegate: AppNetworkListenerDelegate) {
        delegates.add(delegate)
    }

    public func removeDelegate(_ delegate: AppNetworkListenerDelegate) {
        delegates.remove(delegate)
    }

    /// The current network connection status.
    public var status: Status? {
        guard let reachability else {
            return nil
        }
        return Self.status(for: reachability.connection)
    }

    /// Queries the current network connection status immediately.
    public static func currentStatus() -> Status? {
        guard let reachability = try? Reachability() else {
            return nil
        }
        return status(for: reachability.connection)
    }

    private func subscribe() {
        if let reachability {
            NotificationCenter.default.addObserver(self, selector: #selector(reachabilityChanged(_:)), name: .reachabilityChanged, object: reachability)
            try? reachability.startNotifier()
        }
    }

    private func unsubscribe() {
        if let reachability {
            reachability.stopNotifier()
            NotificationCenter.default.removeObserver(self, name: .reachabilityChanged, object: reachability)
        }
    }

    @objc private func reachabilityChanged(_ notification: Notification) {
        guard let reachability = notification.object as? Reachability else {
            return
        }
        let status = Self.status(for: reachability.connection)
        MSLogger.info("🛜🛜🛜 NetworkEnvironment: AppNetworkListener network status changed to \(status.rawValue)", category: .network)
        for delegate in delegates.allObjects {
            if let delegate = delegate as? AppNetworkListenerDelegate {
                delegate.networkStatusDidChange(status)
            }
        }
    }

    private static func status(for connection: Reachability.Connection) -> Status {
        switch connection {
        case .wifi:
            return .wifi
        case .cellular:
            return .cellular
        case .unavailable:
            return .unavailable
        }
    }
}
