//
//  EncryptedRemoteDownloadService+Validation.swift
//  MossClientNet
//

import Foundation

extension EncryptedRemoteDownloadService {
    func validateFullResponse(_ response: URLResponse) throws {
        guard let httpResponse = response as? HTTPURLResponse else {
            throw EncryptedMessageError.invalidHTTPResponse
        }
        guard (200..<300).contains(httpResponse.statusCode) else {
            throw EncryptedMessageError.invalidHTTPStatus(httpResponse.statusCode)
        }
    }

    func validateRangeResponse(
        _ response: URLResponse,
        dataLength: Int,
        expectedRange: ClosedRange<Int>
    ) throws {
        guard let httpResponse = response as? HTTPURLResponse else {
            throw EncryptedMessageError.invalidHTTPResponse
        }
        guard httpResponse.statusCode == 206 else {
            throw EncryptedMessageError.invalidHTTPStatus(httpResponse.statusCode)
        }

        let expectedLength = expectedRange.upperBound - expectedRange.lowerBound + 1
        guard dataLength == expectedLength,
              let contentRange = httpHeaderValue("Content-Range", in: httpResponse),
              Self.contentRangeMatches(contentRange, expectedRange: expectedRange)
        else {
            throw EncryptedMessageError.invalidRangeResponse
        }
    }

    private func httpHeaderValue(_ name: String, in response: HTTPURLResponse) -> String? {
        for (key, value) in response.allHeaderFields {
            guard String(describing: key).caseInsensitiveCompare(name) == .orderedSame else {
                continue
            }
            return String(describing: value)
        }
        return nil
    }

    static func contentRangeMatches(_ contentRange: String, expectedRange: ClosedRange<Int>) -> Bool {
        let trimmedContentRange = contentRange.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmedContentRange.lowercased().hasPrefix("bytes ") else {
            return false
        }
        let rangeAndSize = trimmedContentRange.dropFirst("bytes ".count)
        guard let rangePart = rangeAndSize.split(separator: "/").first else {
            return false
        }
        let bounds = rangePart.split(separator: "-")
        guard bounds.count == 2,
              let lowerBound = Int(bounds[0]),
              let upperBound = Int(bounds[1])
        else {
            return false
        }
        return lowerBound == expectedRange.lowerBound && upperBound == expectedRange.upperBound
    }
}
