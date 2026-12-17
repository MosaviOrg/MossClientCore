//
//  MossRelayApi.swift
//  MossClientRelay
//

import Moya
import MossClientNet
import MossNostrKit

class MossRelayApi: MossApiTarget {
    enum ApiType {
        case queryEvents(filters: [Filter])
    }

    let type: ApiType

    init(type: ApiType) {
        self.type = type
    }

    override var path: String {
        switch type {
        case .queryEvents:
            return "/v2/ws/query"
        }
    }

    override var method: Moya.Method {
        switch type {
        case .queryEvents:
            return .post
        }
    }

    override var task: Moya.Task {
        switch type {
        case .queryEvents(let filters):
            let parameters: [String: [Filter]] = ["filters": filters]
            return .requestJSONEncodable(parameters)
        }
    }
}
