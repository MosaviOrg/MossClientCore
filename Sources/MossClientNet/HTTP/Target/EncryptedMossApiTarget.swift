//
//  EncryptedMossApiTarget.swift
//  MossClientNet
//

import Moya

/// Base Target class that encrypts the API Body according to the host's dynamic configuration.
open class EncryptedMossApiTarget: MossApiTarget, EncryptingBodyTargetType {
    open var shouldEncrypt: Bool {
        NetworkEnvironment.apiEncryptEnabled
    }

    open override var headers: [String: String]? {
        if shouldEncrypt, method == .post || method == .put {
            return ["Content-Type": "text/plain"]
        }
        return super.headers
    }
}
