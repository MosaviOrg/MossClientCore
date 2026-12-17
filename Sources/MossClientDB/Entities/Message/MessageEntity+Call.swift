//
//  MessageEntity+Call.swift
//  MOSS
//

import Foundation
import MossKit

public enum ChatCallState: String, Codable {
    /// The callee rejected the caller.
    case declined
    /// The caller canceled.
    case canceled
    /// Call ended, for dm and group call
    case ended
    /// Call timed out.
    case timeout
    /// In a direct call the other side is busy; both caller and callee show a busy, unconnected record.
    case busy
    /// Group calls only; indicates the call was created.
    case created

    public enum CodingKeys: String, CodingKey {
        case declined
        case canceled
        case ended
        case timeout
        case busy
        case created
    }
}

public enum ChatCallType: String, Codable, CustomStringConvertible {
    /// Voice call.
    case voice
    /// Video call.
    case video
    /// Group call.
    case group

    public enum CodingKeys: String, CodingKey {
        case voice
        case video
        case group
    }

    public var description: String {
        switch self {
        case .voice:
            return "voice call"
        case .video:
            return "video call"
        case .group:
            return "group call"
        }
    }
}
