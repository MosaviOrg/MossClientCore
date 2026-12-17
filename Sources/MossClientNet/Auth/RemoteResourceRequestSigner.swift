//
//  RemoteResourceRequestSigner.swift
//  MossClientNet
//

import Foundation

public enum RemoteResourceRequestSigner {
    public static func signedRequest(_ request: URLRequest) -> URLRequest {
        guard request.url != nil else {
            return request
        }
        do {
            return try NetworkEnvironment.authorize(request)
        } catch {
            // Resource requests keep the behavior of returning the original request when not logged in.
            return request
        }
    }

    /// Generates GET request signature headers for a remote resource; returns nil if no Sign is generated.
    public static func signedHeaders(url: URL) -> [String: String]? {
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        let signedRequest = signedRequest(request)
        guard signedRequest.value(forHTTPHeaderField: "Sign") != nil else {
            return nil
        }
        return signedRequest.allHTTPHeaderFields
    }
}
