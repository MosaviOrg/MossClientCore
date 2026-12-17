//
//  AuthPlugin.swift
//  MossClientNet
//

import Foundation
import MossNostrKit
import Moya

/// Adds Gateway authorization headers such as Sign, Pubkey, and Timestamp to requests.
public struct AuthPlugin: PluginType {
    public init() {}

    public func prepare(_ request: URLRequest, target: any TargetType) -> URLRequest {
        guard let privateKey = target.privateKey,
              let keyPair = KeyPair(privateKeyHex: privateKey) else {
            return request
        }

        let body: Data?
        switch target.task {
        case .requestJSONEncodable, .requestCompositeData:
            body = request.httpBody
        default:
            body = nil
        }

        return GatewayAuth.signRequest(
            urlRequest: request,
            keyPair: keyPair,
            data: body
        )
    }
}
