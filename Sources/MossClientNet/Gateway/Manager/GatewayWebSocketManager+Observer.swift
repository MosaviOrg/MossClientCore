//
//  GatewayWebSocketManager+Observer.swift
//  MossClientNet
//

import Combine
import Foundation
import MossClientCore

// MARK: - Lifecycle Observing

extension GatewayWebSocketManager: AppStatusListenerDelegate, AppNetworkListenerDelegate {
    func startLifecycleObservingIfNeeded() {
        appStatusListener.removeDelegate(self)
        appStatusListener.addDelegate(self)
        AppNetworkListener.shared.removeDelegate(self)
        AppNetworkListener.shared.addDelegate(self)
    }

    func stopLifecycleObserving() {
        lock.lock()
        lastNetworkState = nil
        lock.unlock()

        AppNetworkListener.shared.removeDelegate(self)
        stopGatewaySocketStateObserving()
        appStatusListener.removeDelegate(self)
    }

    func appDidBecomeActive() {
        connectIfNeeded(reason: .foreground)
    }
}

// MARK: - Network

extension GatewayWebSocketManager {

    enum NetworkDetectiveState {
        case networkAvailable
        case networkUnavailable
    }

    func networkStatusDidChange(_ status: AppNetworkListener.Status) {
        switch status {
        case .wifi, .cellular:
            currentNetworkState = .networkAvailable
        case .unavailable:
            currentNetworkState = .networkUnavailable
        }
    }

    private var currentNetworkState: NetworkDetectiveState? {
        get {
            lock.lock()
            defer { lock.unlock() }
            return lastNetworkState
        }
        set {
            lock.lock()
            let oldState = lastNetworkState
            lastNetworkState = newValue
            lock.unlock()

            if let newValue, oldState != newValue {
                networkChanged(to: newValue)
            }
        }
    }

    func getNetworkState() -> NetworkDetectiveState {
        guard let status = AppNetworkListener.shared.status else {
            return .networkUnavailable
        }
        switch status {
        case .unavailable:
            return .networkUnavailable
        case .wifi, .cellular:
            return .networkAvailable
        }
    }

    private func networkChanged(to state: NetworkDetectiveState) {
        guard state == .networkAvailable else {
            return
        }
        connectIfNeeded(reason: .networkRecovered)
    }
}

// MARK: - Gateway State Binding

extension GatewayWebSocketManager {
    func bindGatewaySocketState() {
        let listener = socket.statePublisher.sink { [weak self] state in
            guard let self else {
                return
            }
            switch state {
            case .connected:
                self.handleGatewaySocketConnected()
            case .error(let error):
                self.handleGatewaySocketError(error)
            default:
                break
            }
        }

        lock.lock()
        let oldListener = socketStateListener
        socketStateListener = listener
        lock.unlock()

        oldListener?.cancel()
    }

    func stopGatewaySocketStateObserving() {
        lock.lock()
        let socketStateListener = self.socketStateListener
        self.socketStateListener = nil
        lock.unlock()

        socketStateListener?.cancel()
        clearReconnectState()
    }

    private func handleGatewaySocketConnected() {
        clearReconnectState()
    }

    private func handleGatewaySocketError(_ error: Error) {
        guard shouldReconnectForGatewaySocketError(error) else {
            return
        }

        scheduleReconnectIfNeeded(reason: .socketError)
    }

    private func shouldReconnectForGatewaySocketError(_ error: Error) -> Bool {
        let nsError = error as NSError
        return nsError.code != NSURLErrorCancelled
    }

    private func scheduleReconnectIfNeeded(reason: GatewaySocketActionReason) {
        reconnectQueue.async { [weak self] in
            guard let self else { return }
            guard self.getNetworkState() == .networkAvailable else {
                return
            }
            guard self.scheduledReconnectWorkItem == nil else {
                return
            }

            self.consecutiveReconnectAttempts += 1
            guard self.consecutiveReconnectAttempts < self.maxReconnectAttempts else {
                MSLogger.error(
                    "🛜🛜🛜 NetworkEnvironment: GatewayWebSocketManager reconnect stopped reason: \(reason.rawValue), attempts: \(self.consecutiveReconnectAttempts)",
                    category: .network
                )
                self.socket.markUnavailable()
                return
            }

            let interval = self.consecutiveReconnectAttempts <= 1 ? 0 : self.reconnectRetryInterval
            let workItem = DispatchWorkItem { [weak self] in
                guard let self else { return }
                guard self.scheduledReconnectWorkItem?.isCancelled == false else {
                    return
                }
                self.scheduledReconnectWorkItem = nil
                guard self.getNetworkState() == .networkAvailable else {
                    return
                }

                if let domain = self.socket.url.host {
                    GatewayEnvironment.diagnoseDomain(domain)
                }
                guard self.prepareConnectionActionIfNeeded(reason: reason, logAction: "scheduleReconnectIfNeeded") else {
                    return
                }
                self.socket.reconnect()
            }

            self.scheduledReconnectWorkItem = workItem
            MSLogger.info(
                "🛜🛜🛜 NetworkEnvironment: GatewayWebSocketManager schedule reconnect reason: \(reason.rawValue), interval: \(interval), attempts: \(self.consecutiveReconnectAttempts)",
                category: .network
            )
            self.reconnectQueue.asyncAfter(deadline: .now() + interval, execute: workItem)
        }
    }

}
