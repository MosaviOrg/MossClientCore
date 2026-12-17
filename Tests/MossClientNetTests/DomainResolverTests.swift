//
//  DomainResolverTests.swift
//  MossClientNetTests
//

import MossClientNet
import XCTest

final class DomainResolverTests: XCTestCase {
    /// Numeric addresses do not depend on an external DNS service; this also checks synchronous callback semantics.
    func testNumericAddressesCompleteSynchronouslyOnce() {
        for address in ["127.0.0.1", "::1"] {
            var callbackCount = 0
            var resolvedAddresses: [String] = []

            DomainResolver.resolve(domain: address) { addresses in
                callbackCount += 1
                resolvedAddresses = addresses
            }

            XCTAssertEqual(callbackCount, 1)
            XCTAssertTrue(resolvedAddresses.contains(address))
        }
    }
}
