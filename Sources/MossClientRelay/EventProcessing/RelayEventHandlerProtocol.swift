//
//  RelayEventHandlerProtocol.swift
//  MossClientRelay
//

import Combine
import Foundation
import MossNostrKit

public protocol RelayEventHandlerDelegate: AnyObject {
    /// Verifies the event creation time with ``RelayEventCreatedAtVerifier``.
    /// - Parameters:
    ///   - id: ``RelayEventCreatedAtVerifier.VerifyId``
    ///   - createdAt: The event's created_at.
    ///   - data: The data persisted along with the timestamp.
    /// - Returns: Whether the event should be handled.
    func createdAtVerify(
        id: RelayEventCreatedAtVerifier.VerifyId,
        createdAt: Int64,
        data: Codable?
    ) -> Bool
}

/// Handles events dispatched by ``RelayEventPublisher``.
public protocol RelayEventHandlerProtocol {
    var eventListener: AnyCancellable? { get }
    var keyPair: KeyPair { get }

    /// Optional property.
    /// - Warning: Reference types conforming to this protocol must be stored `weak`.
    var delegate: RelayEventHandlerDelegate? { get set }

    init(keyPair: KeyPair)

    func startHandler()

    /// Optional event handling entry point.
    func handlerEvents(data: RelayEventPublisherData)
}

public let relayEventHandlerGroup = DispatchGroup()
public let relayEventHandlerQueue = DispatchQueue(
    label: "com.relayeventhandler.queue",
    qos: .utility
)

public extension RelayEventHandlerProtocol {
    var delegate: RelayEventHandlerDelegate? {
        get { nil }
        set {}  // swiftlint:disable:this unused_setter_value
    }

    var eventPublisher: RelayEventPublisher {
        return RelayEventPublisher.shared
    }

    func handlerEvents(data: RelayEventPublisherData) {}
}
