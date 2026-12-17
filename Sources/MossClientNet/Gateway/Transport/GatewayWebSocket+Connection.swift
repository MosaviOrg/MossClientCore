//
//  GatewayWebSocket+Connection.swift
//  MossClientNet
//

import Foundation
import MossClientCore
import MossNostrKit

extension GatewayWebSocket {

    // MARK: - Connection

    /// Creates the initial connection. Returns immediately if a task already exists, ensuring the client keeps only one physical connection.
    func connect() {
        lock.lock()
        guard webSocketTask == nil else {
            lock.unlock()
            return
        }
        guard !isUnavailableState(stateSubject.value) else {
            lock.unlock()
            return
        }
        let task: URLSessionWebSocketTask
        do {
            let result = try buildWebSocketTask()
            task = result.task
            webSocketTask = result.task
            encryptionMode = result.encryptionMode
            stateSubject.send(.connecting)
        } catch {
            let oldTask = failConnectionPreparationLocked(error)
            lock.unlock()
            cancelAfterConnectionPreparationFailure(oldTask)
            return
        }
        lock.unlock()

        receive(on: task)
        task.resume()
    }

    /// Immediately replaces the underlying task using the current URL, so the current connection controller can retry after an error.
    func reconnect() {
        lock.lock()
        guard !isUnavailableState(stateSubject.value) else {
            lock.unlock()
            return
        }
        let tasks: (old: URLSessionWebSocketTask?, new: URLSessionWebSocketTask)
        do {
            tasks = try replaceTaskLocked()
        } catch {
            let oldTask = failConnectionPreparationLocked(error)
            lock.unlock()
            cancelAfterConnectionPreparationFailure(oldTask)
            return
        }
        lock.unlock()

        startReplacement(tasks)
    }

    /// After the shared connection is closed, Relay and Call both receive the disconnected state.
    func disconnect() {
        lock.lock()
        let task = webSocketTask
        webSocketTask = nil
        encryptionMode = nil
        cancelPingTimer()
        stateSubject.send(.notConnected)
        lock.unlock()

        task?.cancel(with: .normalClosure, reason: nil)
    }

    /// After reaching the reconnect limit, stops using the current Gateway connection and waits for a newly created socket.
    func markUnavailable() {
        lock.lock()
        let task = webSocketTask
        webSocketTask = nil
        encryptionMode = nil
        cancelPingTimer()
        stateSubject.send(.unavailable)
        lock.unlock()

        task?.cancel(with: .goingAway, reason: nil)
    }

    /// Upstream messages from both Relay and Call are sent through the currently connected Gateway task.
    public func send(_ message: URLSessionWebSocketTask.Message) {
        lock.lock()
        let task = webSocketTask
        let isConnected = isConnectedState(stateSubject.value)
        let encryptionMode = self.encryptionMode
        lock.unlock()

        guard isConnected, let task, let encryptionMode else {
            return
        }
        let outgoingMessage: URLSessionWebSocketTask.Message
        do {
            outgoingMessage = try encryptedMessage(message, encryptionMode: encryptionMode)
        } catch {
            // A local encryption failure does not mean the connection is invalid; only abort this send to avoid triggering a pointless reconnect.
            MSLogger.error(
                "🛜🛜🛜 NetworkEnvironment: GatewayWebSocket encrypt outgoing message error: \(error)",
                category: .network
            )
            return
        }
        task.send(outgoingMessage) { [weak self, weak task] error in
            guard let self, let task, let error else {
                return
            }
            self.handleError(error, from: task)
        }
    }

    // MARK: - Task

    private func buildWebSocketTask() throws -> (task: URLSessionWebSocketTask, encryptionMode: GatewayWebSocketEncryptionMode) {
        // Re-sign on every reconnect to avoid reusing an expired authenticated request.
        var request = GatewayAuth.signRequest(
            urlRequest: URLRequest(url: currentURL),
            keyPair: keyPair,
            data: nil
        )
        let encryption = try makeEncryptionMode()
        if let encryptedAESKey = encryption.encryptedAESKey {
            request.setValue(encryptedAESKey, forHTTPHeaderField: EncryptBodyPlugin.encryptedKeyHeaderField)
        }
        let task = session.webSocketTask(with: request)
        task.delegate = self
        return (task, encryption.mode)
    }

    /// Replaces the current task while the caller holds the lock, ensuring the URL, task, and connection state switch together.
    private func replaceTaskLocked() throws -> (old: URLSessionWebSocketTask?, new: URLSessionWebSocketTask) {
        let oldTask = webSocketTask
        let result = try buildWebSocketTask()
        webSocketTask = result.task
        encryptionMode = result.encryptionMode
        cancelPingTimer()
        stateSubject.send(.connecting)
        return (oldTask, result.task)
    }

    private func startReplacement(_ tasks: (old: URLSessionWebSocketTask?, new: URLSessionWebSocketTask)) {
        // Set the new task as the current task first, then cancel the old task; async callbacks from the old task are ignored by the identity check.
        tasks.old?.cancel(with: .normalClosure, reason: nil)
        receive(on: tasks.new)
        tasks.new.resume()
    }

    /// When generating connection materials fails, clears the current task and hands off to the existing socket error flow to schedule a reconnect.
    private func failConnectionPreparationLocked(_ error: Error) -> URLSessionWebSocketTask? {
        let oldTask = webSocketTask
        webSocketTask = nil
        encryptionMode = nil
        cancelPingTimer()
        stateSubject.send(.error(error))
        return oldTask
    }

    /// Closes the old connection that preceded the connection-material failure, using a fixed close reason of bounded length.
    private func cancelAfterConnectionPreparationFailure(_ task: URLSessionWebSocketTask?) {
        let reason = Data("Gateway connection preparation failed".utf8)
        task?.cancel(with: .goingAway, reason: reason)
    }

    /// URLSessionWebSocketTask receives only one message per receive call; on success, keeps listening on the current task.
    private func receive(on task: URLSessionWebSocketTask) {
        task.receive { [weak self, weak task] result in
            guard let self, let task else {
                return
            }
            switch result {
            case .success(let message):
                guard self.publish(message, from: task) else {
                    return
                }
                self.receive(on: task)
            case .failure(let error):
                self.handleError(error, from: task)
            }
        }
    }

    // MARK: - State

    /// Only errors from the current task can change the shared connection state; cancellation errors from old tasks are ignored.
    func handleError(_ error: Error, from task: URLSessionWebSocketTask) {
        lock.lock()
        guard webSocketTask === task else {
            lock.unlock()
            return
        }
        webSocketTask = nil
        // Only clear the failed task's mode; it is regenerated from the current configuration when the reconnect creates a new task.
        encryptionMode = nil
        cancelPingTimer()
        stateSubject.send(.error(error))
        lock.unlock()
        task.cancel(with: .goingAway, reason: nil)
    }

    private func isCurrent(_ task: URLSessionWebSocketTask) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return webSocketTask === task
    }

    func isConnectedState(_ state: GatewayWebSocketState) -> Bool {
        if case .connected = state {
            return true
        }
        return false
    }

    func isUnavailableState(_ state: GatewayWebSocketState) -> Bool {
        if case .unavailable = state {
            return true
        }
        return false
    }

    /// The URLSession delegate only forwards callbacks; connection state changes remain centralized in the connection logic.
    func handleOpen(_ task: URLSessionWebSocketTask) {
        lock.lock()
        guard webSocketTask === task else {
            lock.unlock()
            return
        }
        stateSubject.send(.connected)
        startPingTimer(for: task)
        lock.unlock()
        MSLogger.info("🛜🛜🛜 NetworkEnvironment: GatewayWebSocket connected url: \(url)", category: .network)
    }

    /// A Gateway close is published as a shared connection error, and the current connection controller schedules subsequent retries.
    func handleClose(_ task: URLSessionWebSocketTask, closeCode: URLSessionWebSocketTask.CloseCode) {
        guard isCurrent(task) else {
            return
        }
        let error = NSError(
            domain: "GatewayWebSocket",
            code: Int(closeCode.rawValue),
            userInfo: [NSLocalizedDescriptionKey: "Gateway WebSocket closed"]
        )
        handleError(error, from: task)
    }
}
