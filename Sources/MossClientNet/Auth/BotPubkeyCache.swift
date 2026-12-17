//
//  BotPubkeyCache.swift
//  MossClientNet
//

import MossKit

private let BOT_PUBKEY_CACHE_NAME = "bot_pubkey_cache_name"

/// Caches bot public keys in memory and persistent storage.
public final class BotPubkeyCache {
    public static let shared = BotPubkeyCache()

    private var pubkey: String?

    public func setPubkey(_ pubkey: String) {
        self.pubkey = pubkey
        KeyValueCache.shared.setObject(pubkey, forKey: BOT_PUBKEY_CACHE_NAME)
    }

    public func getPubkey() -> String? {
        if let p = pubkey {
            return p
        } else {
            pubkey = KeyValueCache.shared.string(forKey: BOT_PUBKEY_CACHE_NAME)
            return pubkey
        }
    }
}
