//
//  RelayEnvironment+Configuration.swift
//  MossClientRelay
//

extension RelayEnvironment {
    /// Relay business constants provided by the host app.
    public struct Configuration {
        /// The public key used to identify server-side voice call messages.
        public let voiceCallMsgServerPubkey: String

        /// The maximum number of chats in a single dense-fetch batch.
        public let batchChatFetchLimit: Int

        /// The maximum number of concurrent batches for dense-fetch tasks.
        public let batchChatFetchConcurrentCount: Int

        /// The maximum retention time for burn-after-read messages on the relay.
        public let maxBARMessageExpiredTime: Int

        public init(
            voiceCallMsgServerPubkey: String,
            batchChatFetchLimit: Int = 13,
            batchChatFetchConcurrentCount: Int = 5,
            maxBARMessageExpiredTime: Int = 30 * 24 * 3600
        ) {
            self.voiceCallMsgServerPubkey = voiceCallMsgServerPubkey
            self.batchChatFetchLimit = batchChatFetchLimit
            self.batchChatFetchConcurrentCount = batchChatFetchConcurrentCount
            self.maxBARMessageExpiredTime = maxBARMessageExpiredTime
        }
    }
}
