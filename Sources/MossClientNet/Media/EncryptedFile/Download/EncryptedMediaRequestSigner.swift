//
//  EncryptedMediaRequestSigner.swift
//  MossClientNet
//

import Foundation

/// Adds authorization headers to encrypted file download requests.
enum EncryptedMediaRequestSigner {
    static func signedRequest(url: URL, range: ClosedRange<Int>? = nil) throws -> URLRequest {
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        if let range {
            request.setValue("bytes=\(range.lowerBound)-\(range.upperBound)", forHTTPHeaderField: "Range")
        }
        return try NetworkEnvironment.authorize(request)
    }

    /// KTVHTTPCache can only consume URL + headers, so the authorized request headers are exported separately here.
    static func signedHeaders(url: URL, range: ClosedRange<Int>? = nil) throws -> [String: String] {
        let request = try signedRequest(url: url, range: range)
        return request.allHTTPHeaderFields ?? [:]
    }
}
