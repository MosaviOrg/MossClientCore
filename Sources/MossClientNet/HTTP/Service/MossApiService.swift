//
//  MossApiService.swift
//  MossClientNet
//

import Alamofire
import MossClientCore
import Foundation
import MossNostrKit
import Moya

open class MossApiService {
    let queue = DispatchQueue(label: "com.moss.api.service.queue")

    public let keyPair: KeyPair

    var requestCancellableMap: [String: Cancellable] = [:]

    public init(keyPair: KeyPair) {
        self.keyPair = keyPair
    }

    // MARK: - Raw Response

    public func fetchRawData<T: Codable>(_ api: MossApiTarget) async throws -> T {
        var api = api
        api.privateKey = keyPair.privateKeyHex
        let provider = try NetworkEnvironment.requiredProvider()

        return try await withCheckedThrowingContinuation { continuation in
            provider.request(api) { [weak self] result in
                guard let self else { return }
                switch result {
                case .success(let response):
                    do {
                        let data: T = try self.decodeResponse(response)
                        continuation.resume(returning: data)
                    } catch {
                        continuation.resume(throwing: error)
                    }
                case .failure(let error):
                    MSLogger.error("🛜🛜🛜 NetworkEnvironment: requestWithRawResponse error: \(error)", category: .network)
                    let mappedError = Self.handleUnderlyingError(error)
                    continuation.resume(throwing: mappedError)
                }
            }
        }
    }

    func decodeResponse<T: Codable>(_ responseData: Response) throws -> T {
        do {
            _ = try responseData.filterSuccessfulStatusCodes()
            return try responseData.map(T.self)
        } catch {
            let url = responseData.request?.url?.absoluteString ?? "Unknown URL"
            let traceID = traceID(from: responseData)
            let responseString = try? responseData.mapString()
            MSLogger.error(
                "🛜🛜🛜 NetworkEnvironment: \(url), traceId: \(traceID), decodeResponse: \(String(describing: responseString)), error: \(error)",
                category: .network
            )

            if case MoyaError.objectMapping(let mappingError, _) = error,
               mappingError is ApiServiceError {
                throw mappingError
            }

            if case MoyaError.statusCode = error {
                throw ApiServiceError.statusCodeError(statusCode: responseData.statusCode)
            }

            throw ApiServiceError.parseError(error)
        }
    }

    open func logApiError(
        url: String,
        traceId: String,
        code: Int,
        msg: String,
        context: String
    ) {
        MSLogger.error(
            "🛜🛜🛜 NetworkEnvironment: \(url), traceId: \(traceId), context: \(context), unhandled code: \(code), msg: \(msg)",
            category: .network
        )
    }

    /// Converts some request errors into ApiServiceError.
    static func handleUnderlyingError(_ error: Error) -> Error {
        guard case let MoyaError.underlying(underlyingError, _) = error,
              let afError = underlyingError as? AFError,
              case let .sessionTaskFailed(sessionError) = afError,
              let nsError = sessionError as NSError?
        else {
            return error
        }

        switch nsError.code {
        case NSURLErrorTimedOut:
            return ApiServiceError.timedout(error: sessionError)
        case NSURLErrorNotConnectedToInternet:
            return ApiServiceError.notConnected(error: sessionError)
        default:
            return error
        }
    }

    func traceID(from response: Response) -> String {
        response.request?.value(forHTTPHeaderField: "Trace-Id") ?? "Unknown-Trace-ID"
    }
}
