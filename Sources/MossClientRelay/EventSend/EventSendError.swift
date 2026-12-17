//
//  EventSendError.swift
//  MOSS
//

import Foundation

public enum EventSendError: LocalizedError {
    /// Unsupported chat type.
    case invalidChatType
    /// JSON encoding failed.
    case jsonEncodingError
    /// The group's genkey could not be found.
    case genkeyNotFound
    /// The client key is missing.
    case missingClientKey
    /// The bot public key could not be found.
    case botPubkeyNotFound

    public var errorDescription: String? {
        switch self {
        case .invalidChatType:
            return "Invalid chat type"
        case .jsonEncodingError:
            return "JSON encoding failed"
        case .genkeyNotFound:
            return "Group genkey not found"
        case .missingClientKey:
            return "Client key is missing"
        case .botPubkeyNotFound:
            return "Bot pubkey not found"
        }
    }
}
