//
//  MessageEntity+Public.swift
//  MOSS
//

import MossNostrKit
import MossKit

extension MessageEntity {
    public var kind: EventKind {
        EventKind(rawValue: _kind)
    }
    public var type: MessageType {
        get {
            // For greeting messages, change the message type to .greeting
            if tags.first(where: { $0.name == TagName.greetings.rawValue }) != nil {
                return .greeting
            }
            return MessageType(rawValue: _type) ?? .unsupported
        }
        set {
            _type = newValue.rawValue
        }
    }
    public var state: MessageState {
        get {
            if let _s = _state, let s = MessageState(rawValue: _s) {
                return s
            }
            return .success
        }
        set {
            _state = newValue.rawValue
        }
    }
    /// Returns the width and height of the image or video.
    public var dim: (width: Int, height: Int)? {
        return tagExtra?.dim
    }
    /// Returns the video/audio duration, in milliseconds.
    public var duration: Int? {
        return tagExtra?.duration
    }
    /// Video cover URL.
    public var coverURL: URL? {
        if let cover = tagExtra?.cover {
            return URL(string: cover)
        }
        return nil
    }

    /// Returns the quoted event id and pubkey.
    public var quote: (id: String, pubkey: String?)? {
        if let tag = tags.first(where: { $0.name == TagName.event.rawValue }) {
            //   name   value  otherParameters
            // ["e", "<value>", "<relqy url>", "quote", "<pubkey>"]
            var pubkey: String?
            if tag.otherParameters.count >= 3 {
                pubkey = tag.otherParameters[2]
            }
            return (id: tag.value, pubkey: pubkey)
        }
        return nil
    }

    public var tagExtra: EventTagExtra? {
        if let str = tags.first(where: { $0.name == TagName.extra.rawValue })?.value {
            return try? str.parse(to: EventTagExtra.self)
        }
        return nil
    }

    public var chatType: ChatType {
        return MessageEntity.getChatType(kind)
    }

    /// Fallback text.
    public var fallbackText: String {
        let tag = tags.first(where: { $0.name == TagName.fallback.rawValue })
        let str = tag?.value
        return str?.localized ?? "chat_upgrade_required_to_view_message_placeholder".localized
    }

    public static func getChatType(_ kind: EventKind) -> ChatType {
        switch kind {
        case .directMessage, .voiceCallMsg, .burnAfterReadMsg:
            return .dm
        case .groupMessage, .groupVoiceCallMsg, .groupBARMessage, .groupBARServerMsg:
            return .group
        case .channelMessage:
            return .channel
        case .teamMessage:
            return .team
        default:
            return .dm
        }
    }

    /// Returns whether the message contains @All or @pubkey.
    public func isMentioned(_ pubkey: String) -> Bool {
        if tagExtra?.mentionAll == true {
            // @All
            return true
        } else if let mentions = tagExtra?.mentions, mentions.firstIndex(of: pubkey) != nil {
            // @pubkey
            return true
        } else {
            return false
        }
    }
}
