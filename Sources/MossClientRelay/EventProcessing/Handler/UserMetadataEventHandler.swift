//
//  UserMetadataEventHandler.swift
//  MossClientRelay
//

import MossClientDB
import Combine
import Foundation
import MossNostrKit

/// Handles user metadata events.
class UserMetadataEventHandler: RelayEventHandlerProtocol {
    weak var delegate: (any RelayEventHandlerDelegate)?
    var eventListener: AnyCancellable?

    var keyPair: KeyPair

    required init(keyPair: KeyPair) {
        self.keyPair = keyPair
    }

    func startHandler() {
        eventListener = eventPublisher.metadataSubscribeEvents
            .sink(receiveValue: { [weak self] event in
                guard let self else {
                    return
                }
                handlerEvents(data: event)
            })
    }

    func handlerEvents(data: RelayEventPublisherData) {
        let event = data.event
        guard let event = event as? MetadataEvent else { return }
        relayEventHandlerQueue.async(group: relayEventHandlerGroup) { [weak self] in
            guard let self else {
                return
            }
            if let metadata = event.userMetadata {
                // Get the value of the a tag.
                guard let coordinates = event.replaceableEventCoordinates() else {
                    return
                }
                let verifyId = coordinates.value
                // Verify createdAt.
                guard self.delegate?.createdAtVerify(id: verifyId, createdAt: event.createdAt, data: metadata) == true else {
                    return
                }
                UserMetadataOpr.shared.updateMetadataIntoDb(pubkey: event.pubkey, metadata: metadata)
                NotificationCenter.default.post(
                    name: .RelayUserMetadataDidUpdate,
                    object: metadata
                )
            }
        }
    }
}
