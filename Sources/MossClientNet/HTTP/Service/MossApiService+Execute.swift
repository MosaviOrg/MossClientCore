//
//  MossApiService+Execute.swift
//  MossClientNet
//

import Moya
import MossClientCore

extension MossApiService {
    /// Executes an API with no response data.
    public func execute(_ api: MossApiTarget, reqID: String? = nil) async throws {
        var api = api
        api.privateKey = keyPair.privateKeyHex
        let provider = try NetworkEnvironment.requiredProvider()

        return try await withCheckedThrowingContinuation { continuation in
            let cancellable = provider.request(api) { [weak self] result in
                defer { self?.removeCancellable(for: reqID) }
                do {
                    try self?.validateResult(result)
                    continuation.resume()
                } catch {
                    continuation.resume(throwing: error)
                }
            }
            appendCancellable(cancellable, for: reqID)
        }
    }

    func validateResult(_ result: Result<Response, MoyaError>) throws {
        switch result {
        case .success(let response):
            try validateResponse(response)
        case .failure(let error):
            MSLogger.error("🛜🛜🛜 NetworkEnvironment: validateResult error: \(error)", category: .network)
            throw Self.handleUnderlyingError(error)
        }
    }

    func validateResponse(_ responseData: Response) throws {
        let url = responseData.request?.url?.absoluteString ?? "Unknown URL"
        let traceID = traceID(from: responseData)
        let response: MossApiEmptyDataResponse = try decodeResponse(responseData)

        guard response.code == 0 else {
            logApiError(
                url: url,
                traceId: traceID,
                code: response.code,
                msg: response.msg,
                context: "validateResponse"
            )
            throw ApiServiceError.requestError(code: response.code, msg: response.msg)
        }
    }
}
