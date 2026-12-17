//
//  EncryptedMessageError.swift
//  MossClientNet
//

import Foundation

/// Common errors on the encrypted file download side.
public enum EncryptedMessageError: LocalizedError {
    case missingKeyPair
    case invalidPath
    case invalidFileKey
    case headerUnavailable
    case unsupportedRequest
    case invalidHTTPResponse
    case invalidHTTPStatus(Int)
    case invalidRangeResponse

    public var errorDescription: String? {
        switch self {
        case .missingKeyPair:
            return "Missing login keypair"
        case .invalidPath:
            return "Invalid encrypted media path"
        case .invalidFileKey:
            return "Invalid encrypted media file key"
        case .headerUnavailable:
            return "Encrypted media header unavailable"
        case .unsupportedRequest:
            return "Unsupported encrypted media request"
        case .invalidHTTPResponse:
            return "Invalid encrypted media HTTP response"
        case .invalidHTTPStatus(let statusCode):
            return "Invalid encrypted media HTTP status: \(statusCode)"
        case .invalidRangeResponse:
            return "Invalid encrypted media range response"
        }
    }
}
