//
//  DatabaseEnvironment.swift
//  MossClientDB
//

/// Client runtime dependencies required by the shared database layer.
///
/// The SDK defines this boundary but has no knowledge of specific App targets or analytics services.
/// Clients must configure it before initializing the database.
public enum DatabaseEnvironment {
    /// Receives database errors so the client can log or otherwise handle them.
    public typealias ErrorReporter = (Error) -> Void
    private static var errorReporter: ErrorReporter?

    /// Whether the account database uses the configured WCDB encryption.
    public private(set) static var shouldEnableCipher = false

    /// Configures the app-side behavior required by the database layer.
    ///
    /// - Parameters:
    ///   - shouldEnableCipher: Whether the current client enables database encryption.
    ///   - errorReporter: Client handler for database errors, for example logging.
    public static func configure(
        shouldEnableCipher: Bool,
        errorReporter: @escaping ErrorReporter
    ) {
        self.shouldEnableCipher = shouldEnableCipher
        self.errorReporter = errorReporter
    }

    /// Forwards a database error to the configured client reporter.
    public static func capture(_ error: Error) {
        errorReporter?(error)
    }
}
