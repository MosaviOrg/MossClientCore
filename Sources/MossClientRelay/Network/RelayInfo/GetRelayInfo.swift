//
//  GetRelayInfo.swift
//  MossClientRelay
//

import Foundation
import Moya
import MossNostrKit

private let getRelayInfoProvider = MoyaProvider<GetRelayInfoTarget>()

/// Fetches relay info over HTTP.

public final class GetRelayInfo {
    public typealias Completion = ((Result<RelayInfo, Error>) -> Void)

    public static func fetch(relayURL: URL, with completion: @escaping Completion) {
        let getRelayInfoTarget = GetRelayInfoTarget(relayURL: relayURL)
        getRelayInfoProvider.request(getRelayInfoTarget) { result in
            switch result {
            case .success(let response):
                let jsonData = response.data

                let result = try? JSONDecoder().decode(RelayInfo.self, from: jsonData)
                if let result {
                    completion(.success(result))
                } else {
                    // JSON decoding failed
                    completion(.failure(NSError(domain: "json decode failed", code: 0)))
                }
            case .failure(let error):
                completion(.failure(error))
            }
        }
    }

}

class GetRelayInfoTarget: TargetType {
    public var path: String = ""

    public private(set) var relayURL: URL
    public private(set) var baseURL: URL

    init(relayURL: URL) {
        self.relayURL = relayURL
        let str = relayURL.absoluteString
        let httpStr = str.replacingOccurrences(of: "wss", with: "https")
        self.baseURL = URL(string: httpStr)!
    }

    public var task: Moya.Task {
        return .requestPlain
    }

    public var method: Moya.Method {
        return .get
    }

    public var headers: [String: String]? {
        var header: [String: String] = [String: String]()
        header["Accept"] = "application/nostr+json"
        return header
    }
}
