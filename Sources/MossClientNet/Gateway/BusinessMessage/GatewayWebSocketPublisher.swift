//
//  GatewayWebSocketPublisher.swift
//  MossClientNet
//

import Combine

public final class GatewayWebSocketPublisher {
    public static let shared = GatewayWebSocketPublisher()

    @Published public private(set) var momentsPublisher = PassthroughSubject<GatewayWebSocketResponseData, Never>()
    @Published public private(set) var groupChatPublisher = PassthroughSubject<GatewayWebSocketResponseData, Never>()
    @Published public private(set) var channelChatPublisher = PassthroughSubject<GatewayWebSocketResponseData, Never>()
    /// Publishing channel for downstream messages from the call service.
    @Published public private(set) var callServicePublisher = PassthroughSubject<GatewayWebSocketResponseData, Never>()

    private init() {}

    func send(_ response: GatewayWebSocketResponse) {
        switch response {
        case .momentsNotification(let data):
            momentsPublisher.send(data)
        case .groupChatNotification(let data):
            groupChatPublisher.send(data)
        case .channelChatNotification(let data):
            channelChatPublisher.send(data)
        case .callServiceNotification(let data):
            callServicePublisher.send(data)
        }
    }
}
