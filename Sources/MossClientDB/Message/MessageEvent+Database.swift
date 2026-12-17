//
//  MessageEvent+Database.swift
//  MossClientDB
//

import MossNostrKit

extension MessageEvent {
    /// Returns the chatId the message belongs to.
    public func getChatId(myPubkey: String) -> String? {
        let msgType = MessageType(rawValue: type)
        switch msgType {
        case .call:
            // For direct-message voice calls, return the other party's pubkey.
            let pubkeys = allValues(forTagName: .pubkey)
            return pubkeys.first { $0 != myPubkey }
        default:
            break
        }

        switch kind {
        case .directMessage, .burnAfterReadMsg:
            if pubkey == myPubkey {
                return firstValueForTagName(.pubkey)
            }
            return pubkey
        case .groupMessage, .groupBARMessage:
            return firstValueForTagName(.id)
        case .channelMessage:
            return firstValueForTagName(.pubkey)
        case .voiceCallMsg:
            let pubkeys = allValues(forTagName: .pubkey)
            return pubkeys.first { $0 != myPubkey }
        case .groupVoiceCallMsg, .groupBARServerMsg:
            return firstValueForTagName(.id)
        default:
            return nil
        }
    }
}
