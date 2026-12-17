//
//  TargetType+PrivateKey.swift
//  MossClientNet
//

import Moya
import ObjectiveC

private var privateKeyKey: UInt8 = 0

extension TargetType {
    /// Request private key used by the network signing and encryption plugins.
    public var privateKey: String? {
        get {
            objc_getAssociatedObject(self, &privateKeyKey) as? String
        }
        set {
            objc_setAssociatedObject(
                self,
                &privateKeyKey,
                newValue,
                .OBJC_ASSOCIATION_RETAIN_NONATOMIC
            )
        }
    }
}
