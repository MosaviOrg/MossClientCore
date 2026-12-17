//
//  GatewayBusinessMessageCenter.swift
//  MossClientNet
//

import Combine
import MossClientCore
import Foundation

/// Message center for Gateway business JSON object messages.
///
/// Only handles generic non-Call business messages, such as Moments and Group Chat.
/// Call protocol messages are still handled by the host's business adapter layer.
final class GatewayBusinessMessageCenter {
    private let lock = NSRecursiveLock()
    private weak var boundSocket: GatewayWebSocket?
    private var messageCancellable: AnyCancellable?

    init() {}
}

extension GatewayBusinessMessageCenter {
    func bind(_ socket: GatewayWebSocket) {
        lock.lock()
        guard boundSocket !== socket else {
            lock.unlock()
            return
        }

        let oldCancellable = messageCancellable
        boundSocket = socket
        messageCancellable = socket.businessMessagePublisher.sink { [weak self, weak socket] message in
            guard let self, let socket, self.isBoundSocket(socket) else {
                return
            }
            self.handleMessage(message)
        }
        lock.unlock()

        oldCancellable?.cancel()
    }

    func unbind(_ socket: GatewayWebSocket) {
        lock.lock()
        guard boundSocket === socket else {
            lock.unlock()
            return
        }

        let oldCancellable = messageCancellable
        messageCancellable = nil
        boundSocket = nil
        lock.unlock()

        oldCancellable?.cancel()
    }
}

private extension GatewayBusinessMessageCenter {
    func isBoundSocket(_ socket: GatewayWebSocket) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return boundSocket === socket
    }

    func handleMessage(_ message: URLSessionWebSocketTask.Message) {
        switch message {
        case .data(let data):
            handleMessageData(data)
        case .string(let string):
            guard let data = string.data(using: .utf8) else {
                MSLogger.error(
                    "🛜🛜🛜 NetworkEnvironment: GatewayBusinessMessageCenter string to data error",
                    category: .network
                )
                return
            }
            handleMessageData(data)
        @unknown default:
            break
        }
    }

    func handleMessageData(_ data: Data) {
        if let response = try? GatewayWebSocketResponse(with: data) {
            GatewayWebSocketPublisher.shared.send(response)
        }
    }
}
