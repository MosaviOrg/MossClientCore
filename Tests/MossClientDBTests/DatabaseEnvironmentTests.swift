//
//  DatabaseEnvironmentTests.swift
//  MossClientCore
//

import XCTest
@testable import MossClientDB

/// Verifies that the database encryption switch and error monitoring still use the host configuration.
final class DatabaseEnvironmentTests: XCTestCase {
    private enum StubError: Error {
        case expected
    }

    func testConfigureUsesClientProvidedDependencies() {
        var capturedError = false

        DatabaseEnvironment.configure(
            shouldEnableCipher: true,
            errorReporter: { error in
                capturedError = error is StubError
            }
        )

        DatabaseEnvironment.capture(StubError.expected)

        XCTAssertTrue(DatabaseEnvironment.shouldEnableCipher)
        XCTAssertTrue(capturedError)
    }
}
