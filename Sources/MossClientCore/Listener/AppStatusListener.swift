//
//  AppStatusListener.swift
//  MossClientCore
//

import Combine
import Foundation
import MossKitExtension
import UIKit

public let appStatusListener = AppStatusListener()

/// Observes app state changes, such as entering the foreground or background.
public final class AppStatusListener {

    @Published public private(set) var status: AppStatus = .active

    private var delegates = NSHashTable<AnyObject>.weakObjects()

    /// The time the app entered the foreground.
    public private(set) var timeOfAppDidBecomeActive: Int = 0
    /// The time the app entered the background.
    public private(set) var timeOfAppDidEnterBackground: Int = 0

    public init() {
        subscribeToAppStatusNotifications()
    }

    deinit {
        unsubscribeToAppStatusNotifications()
    }

    public func addDelegate(_ delegate: AppStatusListenerDelegate) {
        delegates.add(delegate)
    }

    public func removeDelegate(_ delegate: AppStatusListenerDelegate) {
        delegates.remove(delegate)
    }

    private func subscribeToAppStatusNotifications() {
        let notificationCenter = NotificationCenter.default

        notificationCenter.addObserver(self, selector: #selector(appDidBecomeActive), name: UIApplication.didBecomeActiveNotification, object: nil)
        notificationCenter.addObserver(self, selector: #selector(appWillResignActive), name: UIApplication.willResignActiveNotification, object: nil)
        notificationCenter.addObserver(self, selector: #selector(appDidEnterBackground), name: UIApplication.didEnterBackgroundNotification, object: nil)
    }

    private func unsubscribeToAppStatusNotifications() {
        let notificationCenter = NotificationCenter.default
        notificationCenter.removeObserver(self, name: UIApplication.didBecomeActiveNotification, object: nil)
        notificationCenter.removeObserver(self, name: UIApplication.willResignActiveNotification, object: nil)
        notificationCenter.removeObserver(self, name: UIApplication.didEnterBackgroundNotification, object: nil)
    }

    /// Became active.
    @objc private func appDidBecomeActive() {
        handleAppStatusChange(AppStatus.active)
    }

    /// Will resign active.
    @objc private func appWillResignActive() {
        handleAppStatusChange(AppStatus.willResignActive)
    }

    /// Entered the background.
    @objc private func appDidEnterBackground() {
        handleAppStatusChange(AppStatus.didEnterBackground)
    }

    /// Handles an app state change.
    private func handleAppStatusChange(_ status: AppStatus) {
        self.status = status
        switch status {
        case .active:
            timeOfAppDidBecomeActive = Date().currentTimestamp
            for delegate in delegates.allObjects {
                if let delegate = delegate as? AppStatusListenerDelegate {
                    // Notify the delegate.
                    delegate.appDidBecomeActive()
                }
            }
        case .willResignActive:
            for delegate in delegates.allObjects {
                if let delegate = delegate as? AppStatusListenerDelegate {
                    // Notify the delegate.
                    delegate.appWillResignActive()
                }
            }
        case .didEnterBackground:
            timeOfAppDidEnterBackground = Date().currentTimestamp
            for delegate in delegates.allObjects {
                if let delegate = delegate as? AppStatusListenerDelegate {
                    // Notify the delegate.
                    delegate.appDidEnterBackground()
                }
            }
        }
    }
}

public enum AppStatus {
    case active
    case willResignActive
    case didEnterBackground
}

public protocol AppStatusListenerDelegate: AnyObject {
    func appDidBecomeActive()
    func appWillResignActive()
    func appDidEnterBackground()
}

public extension AppStatusListenerDelegate {
    func appDidBecomeActive() {}
    func appWillResignActive() {}
    func appDidEnterBackground() {}
}
