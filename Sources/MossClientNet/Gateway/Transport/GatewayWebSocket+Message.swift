//
//  GatewayWebSocket+Message.swift
//  MossClientNet
//

import Foundation
import MossClientCore

extension GatewayWebSocket {

    // MARK: - Message Routing

    /// Handles messages only from the current task and routes them to the matching protocol handler based on the top-level JSON structure.
    func publish(_ message: URLSessionWebSocketTask.Message, from task: URLSessionWebSocketTask) -> Bool {
        lock.lock()
        // Confirm the task is valid before decrypting, to avoid an old task using the new connection's AES key.
        guard webSocketTask === task, let encryptionMode else {
            lock.unlock()
            return false
        }
        lock.unlock()

        let plaintextMessage: URLSessionWebSocketTask.Message
        do {
            plaintextMessage = try decryptedMessage(message, encryptionMode: encryptionMode)
        } catch {
            handleError(error, from: task)
            return false
        }

        let destination = messageDestination(for: plaintextMessage)
        lock.lock()
        // A reconnect may happen during decryption; confirm again before allowing the old task's message to be published.
        guard webSocketTask === task else {
            lock.unlock()
            return false
        }
        switch destination {
        case .nostr:
            nostrMessageSubject.send(plaintextMessage)
        case .business:
            businessMessageSubject.send(plaintextMessage)
        case .unknown:
            break
        }
        let shouldContinue = webSocketTask === task
        lock.unlock()

        if case .unknown = destination {
            MSLogger.error(
                "🛜🛜🛜 NetworkEnvironment: GatewayWebSocket received unsupported message structure",
                category: .network
            )
        }
        return shouldContinue
    }

    /// Gateway keeps the original message structure and routes it once based on the first non-JSON-whitespace byte.
    private func messageDestination(for message: URLSessionWebSocketTask.Message) -> MessageDestination {
        let firstByte: UInt8?
        switch message {
        case .data(let data):
            firstByte = data.first(where: { isJSONWhitespace($0) == false })
        case .string(let string):
            firstByte = string.utf8.first(where: { isJSONWhitespace($0) == false })
        @unknown default:
            firstByte = nil
        }

        guard let firstByte else {
            return .unknown
        }
        switch firstByte {
        case CharacterByte.array:
            return .nostr
        case CharacterByte.object:
            return .business
        default:
            return .unknown
        }
    }

    private func isJSONWhitespace(_ byte: UInt8) -> Bool {
        byte == CharacterByte.space ||
            byte == CharacterByte.tab ||
            byte == CharacterByte.lineFeed ||
            byte == CharacterByte.carriageReturn
    }
}

private extension GatewayWebSocket {
    enum MessageDestination {
        case nostr
        case business
        case unknown
    }

    enum CharacterByte {
        static let tab: UInt8 = 0x09
        static let lineFeed: UInt8 = 0x0A
        static let carriageReturn: UInt8 = 0x0D
        static let space: UInt8 = 0x20
        static let array: UInt8 = 0x5B
        static let object: UInt8 = 0x7B
    }
}
