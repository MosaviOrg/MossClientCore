//
//  GatewayAuth.swift
//  MossClientNet
//

import Foundation
import MossKit
import MossNostrKit

/// Builds the Gateway signature using the given KeyPair and host-provided request header information.
public class GatewayAuth {
    public static func signRequest(urlRequest: URLRequest, keyPair: KeyPair, data: Data? = nil) -> URLRequest {
        guard let delegate = NetworkEnvironment.delegate else {
            preconditionFailure("Network environment delegate is not configured")
        }
        var request = urlRequest
        request.setValue(delegate.userAgent, forHTTPHeaderField: "User-Agent")
        guard let url = request.url else {
            return request
        }
        let timestamp = String(Date().currentTimestamp)
        request.setValue(timestamp, forHTTPHeaderField: "Timestamp")
        request.setValue(keyPair.publicKeyHex, forHTTPHeaderField: "Pubkey")
        let deviceID = delegate.deviceID
        request.setValue(deviceID, forHTTPHeaderField: "Device-ID")

        var signParams = [String: AnyHashable]()
        signParams["Pubkey"] = keyPair.publicKeyHex
        signParams["Timestamp"] = timestamp
        signParams["Method"] = request.httpMethod
        if let queryString = url.query {
            signParams["Path"] = url.path + "?" + queryString
        } else {
            signParams["Path"] = url.path
        }
        if let data {
            signParams["Data"] = String(data: data, encoding: .utf8)
        } else {
            signParams["Data"] = "{}"
        }
        signParams["Token"] = delegate.apiKey

        let signStr = signParams.urlQueryString(sorted: true)
        let signStrMD5 = signStr?.md5
        if let signStrMD5Data = signStrMD5?.data(using: .utf8) {
            let signStrSHA256 = signStrMD5Data.sha256String
            do {
                let sign = try keyPair.sign(signStrSHA256)
                request.setValue(sign, forHTTPHeaderField: "Sign")
                return request
            } catch {
                return request
            }
        }
        return request
    }
}
