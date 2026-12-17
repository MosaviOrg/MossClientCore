import Foundation
import MossClientNet

/// Default addresses and credentials for tests; each test delegate overrides only the configuration its cases care about.
extension NetworkEnvironmentDelegate {
    var baseURL: String {
        "https://example.com"
    }

    var chatCallURL: String {
        "https://example.com"
    }

    var defaultRelayURLs: [String] {
        []
    }

    var apiKey: String {
        "test-api-key"
    }

    var encryptedFileSalt: String? {
        nil
    }
}
