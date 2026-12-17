//
//  MSLogger.swift
//  MossClientCore
//

import Foundation
import Logger
import OSLog

public enum MSLogger {
    public enum Category: String {
        case none = ""
        case app = "App"
        case account = "Account"
        case contact = "Contact"
        case chat = "Chat"
        case call = "Call"
        case moments = "Moments"
        case webview = "WebView"
        case database = "Database"
        case network = "Network"
        case `extension` = "Extension"

        // Relay & Event
        case relay = "Relay"
        case event = "Event"
        case sendEvent = "SendEvent"
    }

    /// The log output mode, set by the host according to its build configuration.
    public enum Mode {
        /// Writes to OSLog, including debug logs.
        case console
        /// Writes to a file, excluding debug logs.
        case file
        /// Writes to a file, including debug logs.
        case fileWithDebug
    }

    #if DEBUG
    public static var mode: Mode = .console
    #else
    public static var mode: Mode = .file
    #endif

    private static var enableLogger: Bool { mode != .console }
    private static var enableOSLog: Bool { mode == .console }
    private static let moss = "MOSS"
    // Logger writes files synchronously, so all writes are moved to a serial background queue to avoid blocking the calling thread.
    private static let logQueue = DispatchQueue(label: "com.moss.logger", qos: .utility)

    public static func osLog(category: Category = .none) -> Logger {
        return Logger(subsystem: MSLogger.moss, category: category.rawValue)
    }

    /// Debug logs are emitted only in console mode and fileWithDebug mode.
    public static func debug(_ str: String, category: Category = .none) {
        guard mode != .file else {
            return
        }
        if enableLogger {
            logQueue.async {
                Log.shared.debug(str)
            }
        }
        if enableOSLog {
            osLog(category: category).debug("\(str)")
        }
    }

    public static func error(_ str: String, category: Category = .none) {
        if enableLogger {
            logQueue.async {
                Log.shared.error(str)
            }
        }
        if enableOSLog {
            osLog(category: category).error("\(str)")
        }
    }

    public static func info(_ str: String, category: Category = .none) {
        if enableLogger {
            logQueue.async {
                Log.shared.info(str)
            }
        }
        if enableOSLog {
            osLog(category: category).info("\(str)")
        }
    }
}
