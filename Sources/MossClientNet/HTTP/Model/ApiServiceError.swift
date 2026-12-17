//
//  ApiServiceError.swift
//  MossClientNet
//

import Foundation

public enum ApiServiceError: LocalizedError {
    /// The server returned a business error.
    case requestError(code: Int, msg: String)
    /// The response data is not empty but failed to parse.
    case parseError(Error?)
    /// The system is under maintenance.
    case systemUpdateError(msg: String?)
    /// The network request timed out.
    case timedout(error: Error?)
    /// The network connection failed.
    case notConnected(error: Error?)
    /// The response data is an empty object.
    case emptyResponseData
    /// The HTTP status code is outside the success range.
    case statusCodeError(statusCode: Int)

    public var code: Int {
        switch self {
        case .requestError(let code, _):
            return code
        case .parseError:
            return -1
        case .systemUpdateError:
            return -2
        case .timedout:
            return -3
        case .notConnected:
            return -4
        case .emptyResponseData:
            return -5
        case .statusCodeError:
            return -6
        }
    }

    public var errorDescription: String? {
        switch self {
        case .requestError(let code, let msg):
            return "Request Error - Code: \(code), Message: \(msg)"
        case .parseError(let error):
            if let error {
                return "Parse Error - \(error.localizedDescription)"
            }
            return "Parse Error - Unknown parsing error"
        case .systemUpdateError(let msg):
            if let msg {
                return "System Update Error - \(msg)"
            }
            return "System Update Error"
        case .timedout(let error):
            if let error {
                return "Timed Out - \(error.localizedDescription)"
            }
            return "Timed Out - The request timed out"
        case .notConnected(let error):
            if let error {
                return "Not Connected - \(error.localizedDescription)"
            }
            return "Not Connected - Network connection failed"
        case .emptyResponseData:
            return "Empty Response Data - The response data is empty"
        case .statusCodeError(let statusCode):
            return "Status Code Error - HTTP Status Code: \(statusCode)"
        }
    }
}
