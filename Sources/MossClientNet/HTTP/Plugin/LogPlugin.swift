//
//  LogPlugin.swift
//  MossClientNet
//

import Foundation
import MossClientCore
import Moya

public protocol LoggingTargetType: TargetType {
    var shouldLogging: Bool { get }
}

/// Request logging plugin that prints request and response information.
public struct LogPlugin: PluginType {
    public init() {}

    private static let TraceIdKey = "Trace-Id"

    /// Stores request start times.
    private static var requestStartTimes: [String: Date] = [:]
    private static let lock = NSLock()

    public func willSend(_ request: RequestType, target: any TargetType) {
        // Check whether to log: only print when the protocol is implemented and shouldLogging == true.
        guard let loggingTarget = target as? LoggingTargetType, loggingTarget.shouldLogging else {
            return
        }

        guard let traceId = request.request?.value(forHTTPHeaderField: Self.TraceIdKey) else {
            return
        }

        // Record the request start time.
        Self.lock.lock()
        Self.requestStartTimes[traceId] = Date()
        Self.lock.unlock()
    }

    public func process(
        _ result: Result<Response, MoyaError>,
        target: any TargetType
    ) -> Result<Response, MoyaError> {
        // Check whether to log: only print when the protocol is implemented and shouldLogging == true.
        guard let loggingTarget = target as? LoggingTargetType, loggingTarget.shouldLogging else {
            return result
        }

        let endTime = Date()

        let url: String
        let method: String
        let traceId: String
        let requestBody: String?
        let startTime: Date?

        switch result {
        case .success(let response):
            url = response.request?.url?.absoluteString ?? "Unknown URL"
            method = response.request?.httpMethod ?? "Unknown"
            traceId = response.request?.value(forHTTPHeaderField: Self.TraceIdKey) ?? "Unknown"
            requestBody = Self.formatRequestBody(response.request, target: target)

            // Get the start time.
            Self.lock.lock()
            startTime = Self.requestStartTimes.removeValue(forKey: traceId)
            Self.lock.unlock()

            let duration = Self.calculateDuration(from: startTime, to: endTime)
            let httpCode = response.statusCode
            let responseBody = Self.formatBody(response.data)

            let timestamp = Self.formatTimestamp(startTime ?? endTime)

            var logMessage = "\(timestamp) \(method) \(url) TraceID:\(traceId) --> \(duration) HttpCode:\(httpCode)"
            logMessage += "\n >>> Request Body:\n\(requestBody ?? "nil")"
            if httpCode == 200 {
                logMessage += "\n <<< Response Body:\n\(responseBody ?? "nil")"
            }

            MSLogger.debug("🛜🛜🛜 NetworkEnvironment: " + logMessage, category: .network)

        case .failure(let error):
            let request = error.response?.request
            url = request?.url?.absoluteString ?? "Unknown URL"
            method = request?.httpMethod ?? "Unknown"
            traceId = request?.value(forHTTPHeaderField: Self.TraceIdKey) ?? "Unknown"
            requestBody = Self.formatRequestBody(request, target: target)

            // Get the start time.
            Self.lock.lock()
            startTime = Self.requestStartTimes.removeValue(forKey: traceId)
            Self.lock.unlock()

            let duration = Self.calculateDuration(from: startTime, to: endTime)
            let httpCode = error.response?.statusCode ?? 0

            let timestamp = Self.formatTimestamp(startTime ?? endTime)

            var logMessage = "\(timestamp) \(method) \(url) TraceID:\(traceId) --> \(duration) HttpCode:\(httpCode)"
            logMessage += "\nRequest Body:\n\(requestBody ?? "nil")"
            logMessage += "\nError: \(error.localizedDescription)"

            MSLogger.debug("🛜🛜🛜 NetworkEnvironment: " + logMessage, category: .network)
        }

        return result
    }

    // MARK: - Private

    private static func formatTimestamp(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy/M/d H:mm:ss"
        return formatter.string(from: date)
    }

    private static func calculateDuration(from startTime: Date?, to endTime: Date) -> String {
        guard let startTime else {
            return "?ms"
        }
        let duration = endTime.timeIntervalSince(startTime) * 1000
        return String(format: "%.0fms", duration)
    }

    private static func formatBody(_ data: Data?) -> String? {
        guard let data, !data.isEmpty else {
            return nil
        }
        return String(data: data, encoding: .utf8)
    }

    /// Gets the pre-encryption request body from the Target task, for plaintext logging.
    private static func formatRequestBody(
        _ request: URLRequest?,
        target: any TargetType
    ) -> String? {
        let body: Data?
        switch target.task {
        case .requestJSONEncodable(let encodable):
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
            body = try? encoder.encode(encodable)
        case .requestCompositeData(let bodyData, _):
            body = bodyData
        default:
            body = request?.httpBody
        }
        return formatBody(body)
    }
}
