//
//  FetchedEventFilter.swift
//  MossClientRelay
//

import MossClientCore
import MossNostrKit

/// Checks events that reach the client without a relay connection, such as events returned by
/// HTTP APIs.
///
/// Relays already drop events whose id or signature is invalid (`ReceivedEventVerifier` in
/// MossNostrKit). Events from HTTP responses skip that path, so every such entry point must
/// filter them here before they are converted, stored or published. Otherwise whoever can shape
/// a response could make the client accept events that claim another user's public key.
public enum FetchedEventFilter {
    /// Returns true when the event's id and signature are valid. Logs only the event id when not.
    public static func isValid(
        _ event: NostrEvent,
        source: String,
        verifier: ReceivedEventVerifier = .shared
    ) -> Bool {
        guard verifier.isValid(event) else {
            MSLogger.error("\(source) dropped event with invalid id or signature: \(event.id)", category: .relay)
            return false
        }
        return true
    }

    /// Returns the events whose id and signature are valid, keeping their order.
    public static func validEvents<Event: NostrEvent>(
        _ events: [Event],
        source: String,
        verifier: ReceivedEventVerifier = .shared
    ) -> [Event] {
        events.filter { isValid($0, source: source, verifier: verifier) }
    }
}
