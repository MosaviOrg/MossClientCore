//
//  GatewayWebSocket+Delegate.swift
//  MossClientNet
//

import Foundation

extension GatewayWebSocket: URLSessionWebSocketDelegate {
    /// An old task may open after it has been replaced; the main class decides whether to publish connected.
    public func urlSession(
        _ session: URLSession,
        webSocketTask: URLSessionWebSocketTask,
        didOpenWithProtocol protocol: String?
    ) {
        handleOpen(webSocketTask)
    }

    /// Forwards close events to the main class, which handles current-task validation and error state in one place.
    public func urlSession(
        _ session: URLSession,
        webSocketTask: URLSessionWebSocketTask,
        didCloseWith closeCode: URLSessionWebSocketTask.CloseCode,
        reason: Data?
    ) {
        handleClose(webSocketTask, closeCode: closeCode)
    }
}
