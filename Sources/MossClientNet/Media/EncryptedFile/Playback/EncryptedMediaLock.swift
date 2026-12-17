//
//  EncryptedMediaLock.swift
//  MossClientNet
//

import Foundation

extension NSLock {
    func encryptedMediaSync<T>(_ body: () throws -> T) rethrows -> T {
        lock()
        defer { unlock() }
        return try body()
    }
}
