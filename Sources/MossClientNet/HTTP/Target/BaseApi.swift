//
//  BaseApi.swift
//  MossClientNet
//

import Foundation
import Moya

open class BaseApi: TargetType {
    public init() {}

    open var baseURL: URL {
        NetworkEnvironment.baseURL
    }

    open var path: String {
        ""
    }

    open var method: Moya.Method {
        .get
    }

    open var task: Moya.Task {
        .requestPlain
    }

    open var headers: [String: String]? {
        ["Content-Type": "application/json"]
    }
}
