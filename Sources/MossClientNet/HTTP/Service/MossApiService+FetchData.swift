//
//  MossApiService+FetchData.swift
//  MossClientNet
//

import Moya
import MossClientCore

extension MossApiService {
    /// Executes an API that returns response data.
    public func fetchData<T: Codable>(
        _ api: MossApiTarget,
        reqID: String? = nil
    ) async throws -> T {
        var api = api
        api.privateKey = keyPair.privateKeyHex
        let provider = try NetworkEnvironment.requiredProvider()

        return try await withCheckedThrowingContinuation { continuation in
            let cancellable = provider.request(api) { [weak self] result in
                guard let self else { return }
                defer { removeCancellable(for: reqID) }
                do {
                    let data: T = try processResponse(result)
                    continuation.resume(returning: data)
                } catch {
                    continuation.resume(throwing: error)
                }
            }
            appendCancellable(cancellable, for: reqID)
        }
    }

    func processResponse<T: Codable>(_ result: Result<Response, MoyaError>) throws -> T {
        switch result {
        case .success(let response):
            return try extractData(response)
        case .failure(let error):
            MSLogger.error("🛜🛜🛜 NetworkEnvironment: processResponse error: \(error)", category: .network)
            throw Self.handleUnderlyingError(error)
        }
    }

    func extractData<T: Codable>(_ responseData: Response) throws -> T {
        let url = responseData.request?.url?.absoluteString ?? "Unknown URL"
        let traceID = traceID(from: responseData)
        let response: MossApiResponse<T> = try decodeResponse(responseData)

        guard response.code == 0 else {
            logApiError(
                url: url,
                traceId: traceID,
                code: response.code,
                msg: response.msg,
                context: "extractData"
            )
            throw ApiServiceError.requestError(code: response.code, msg: response.msg)
        }

        guard let data = response.data else {
            let responseString = try? responseData.mapString()
            MSLogger.error(
                "🛜🛜🛜 NetworkEnvironment: \(url), traceId: \(traceID), extractData parse error with data: \(String(describing: responseString))",
                category: .network
            )
            throw ApiServiceError.emptyResponseData
        }

        return data
    }
}
