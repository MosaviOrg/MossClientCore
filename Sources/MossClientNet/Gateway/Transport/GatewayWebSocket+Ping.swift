//
//  GatewayWebSocket+Ping.swift
//  MossClientNet
//

import Foundation

extension GatewayWebSocket {

    // MARK: - Ping

    /// Only the current task may send Ping frames, to prevent old timers from interfering with the new connection after a reconnect.
    func startPingTimer(for task: URLSessionWebSocketTask) {
        cancelPingTimer()
        let timer = DispatchSource.makeTimerSource()
        timer.schedule(deadline: .now() + pingInterval, repeating: pingInterval)
        timer.setEventHandler { [weak self, weak task] in
            guard let task else { return }
            self?.sendPing(on: task)
        }
        pingTimer = timer
        timer.resume()
    }

    func cancelPingTimer() {
        pingTimer?.cancel()
        pingTimer = nil
    }

    private func sendPing(on task: URLSessionWebSocketTask) {
        lock.lock()
        guard webSocketTask === task, isConnectedState(stateSubject.value) else {
            lock.unlock()
            return
        }
        lock.unlock()
        task.sendPing { [weak self, weak task] error in
            guard let self, let task, let error else {
                return
            }
            self.handleError(error, from: task)
        }
    }
}
