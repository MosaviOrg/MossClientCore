//
//  RelayEventHandlerManager.swift
//  MossClientRelay
//

import Foundation
import MossNostrKit

/// The handler type for each event; extend this enum when adding handling for a new event.
enum RelayEventHandlerType: CaseIterable {
    case chatExtAttr
    case directMessage
    case contactRelationship
    case deletion
    case giftWrap
    case userMetadata
    case burnAfterReadTTL

    var handler: RelayEventHandlerProtocol.Type {
        switch self {
        case .chatExtAttr:
            return ChatExtAttrEventHandler.self
        case .directMessage:
            return MessageEventHandler.self
        case .contactRelationship:
            return ContactRelationshipEventHandler.self
        case .deletion:
            return DeletionEventHandler.self
        case .giftWrap:
            return GiftWrapEventHandler.self
        case .userMetadata:
            return UserMetadataEventHandler.self
        case .burnAfterReadTTL:
            return BurnAfterReadTTLEventHandler.self
        }
    }
}

/// Manager that dispatches relay events for handling once they are returned.
public class RelayEventHandlerManager: NSObject {
    private var handlerMap: [RelayEventHandlerType: RelayEventHandlerProtocol] = [:]

    let keyPair: KeyPair
    let relayEventCreatedAtVerify: RelayEventCreatedAtVerifier
    public init(keyPair: KeyPair) {
        self.keyPair = keyPair
        self.relayEventCreatedAtVerify = RelayEventCreatedAtVerifier()
        super.init()
        initHandler()
    }

    private func initHandler() {
        RelayEventHandlerType.allCases.forEach { type in
            let handlerClass = type.handler
            var handler = handlerClass.init(keyPair: keyPair)
            handler.delegate = self
            handlerMap[type] = handler
        }
    }

    public func startHandler() {
        handlerMap.forEach { (_, value) in
            value.startHandler()
        }
    }
}

extension RelayEventHandlerManager: RelayEventHandlerDelegate {
    public func createdAtVerify(id: RelayEventCreatedAtVerifier.VerifyId, createdAt: Int64, data: (any Codable)?) -> Bool {
        return self.relayEventCreatedAtVerify.verify(id: id, createdAt: createdAt, data: data)
    }
}

enum RelayEventHandlerError: LocalizedError {
    /// Received an unsupported event type.
    case unsupportedEvent
    /// Event sender verification failed.
    case validateSenderFailed

    var errorDescription: String? {
        switch self {
        case .unsupportedEvent:
            return "Unsupported event type"
        case .validateSenderFailed:
            return "Sender validation failed"
        }
    }
}
