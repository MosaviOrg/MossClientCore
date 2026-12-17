//
//  TracePlugin.swift
//  MossClientNet
//

import Foundation
import Moya

/// Adds a Trace ID to the request headers.
/// - Important: The Trace field is not part of the Auth signature and must run after AuthPlugin.
public struct TracePlugin: PluginType {
    static let traceIdKey = "Trace-Id"
    static let rootTraceIdKey = "Root-Trace-Id"

    /// Generated after App launch and unchanged for the app's lifetime.
    static let rootTraceId = UUID().uuidString

    public init() {}

    public func prepare(_ request: URLRequest, target: any TargetType) -> URLRequest {
        var mutableRequest = request
        mutableRequest.setValue(Self.rootTraceId, forHTTPHeaderField: Self.rootTraceIdKey)
        mutableRequest.setValue(UUID().uuidString, forHTTPHeaderField: Self.traceIdKey)
        return mutableRequest
    }

    public static func getTraceId(from response: Response) -> String {
        response.request?.value(forHTTPHeaderField: traceIdKey) ?? "Unknown-Trace-ID"
    }
}
