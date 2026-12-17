//
//  EventTagExtra.swift
//  MossClientDB
//

import Foundation

/// Business extension info carried by Moss messages in the `extra` tag.
public struct EventTagExtra: Codable {
    /// Original width and height of the image or video, formatted as `<width>x<height>`.
    private var dimension: String?

    /// Video, voice, or call duration, in milliseconds.
    public var duration: Int?
    /// Voice call status.
    public var chatCallState: String?
    /// Voice call type.
    public var chatCallType: String?
    /// Caller pubkey.
    public var caller: String?
    /// File name.
    public var fileName: String?
    /// File size, in bytes.
    public var fileSize: Int64?

    /// Pubkeys of mentioned users.
    public var mentions: [String]?
    /// Whether everyone is mentioned.
    public var mentionAll: Bool?

    /// Legacy video cover field, used only for compatibility with historical messages.
    public var cover: String?
    /// Image thumbnail or video cover.
    public var thumbnail: String?

    /// File encryption key, Base64-encoded.
    public var fileKey: String?

    public var dim: (width: Int, height: Int)? {
        get {
            guard let dimension else {
                return nil
            }
            let components = dimension.split(separator: "x")
            guard components.count == 2,
                  let width = Int(components[0]),
                  let height = Int(components[1]) else {
                return nil
            }
            return (width: width, height: height)
        }
        set {
            if let newValue {
                dimension = "\(newValue.width)x\(newValue.height)"
            } else {
                dimension = nil
            }
        }
    }

    enum CodingKeys: String, CodingKey {
        case dimension = "dim"
        case duration
        case chatCallState = "chat_call_state"
        case chatCallType = "chat_call_type"
        case caller, mentions
        case mentionAll = "mention_all"
        case fileName = "file_name"
        case fileSize = "file_size"
        case cover
        case fileKey = "file_key"
        case thumbnail
    }

    public init(
        dim: (width: Int, height: Int)? = nil,
        duration: Int? = nil,
        chatCallState: String? = nil,
        chatCallType: String? = nil,
        caller: String? = nil,
        fileName: String? = nil,
        fileSize: Int64? = nil,
        mentions: [String]? = nil,
        mentionAll: Bool? = nil,
        cover: String? = nil,
        thumbnail: String? = nil,
        fileKey: String? = nil
    ) {
        self.dim = dim
        self.duration = duration
        self.chatCallState = chatCallState
        self.chatCallType = chatCallType
        self.caller = caller
        self.fileName = fileName
        self.fileSize = fileSize
        self.mentions = mentions
        self.mentionAll = mentionAll
        self.cover = cover
        self.thumbnail = thumbnail
        self.fileKey = fileKey
    }
}
