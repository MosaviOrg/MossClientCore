//
//  SortBodyPlugin.swift
//  MossClientNet
//

import Foundation
import Moya

/// Re-encodes the JSON request body with keys sorted.
public struct SortBodyPlugin: PluginType {
    public init() {}

    public func prepare(_ request: URLRequest, target: any TargetType) -> URLRequest {
        var mutableRequest = request
        switch target.task {
        case .requestJSONEncodable(let encodable):
            mutableRequest.httpBody = sortedKeys(encodable)
        default:
            break
        }
        return mutableRequest
    }

    private func sortedKeys(_ encodable: Encodable) -> Data? {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return try? encoder.encode(encodable)
    }
}
