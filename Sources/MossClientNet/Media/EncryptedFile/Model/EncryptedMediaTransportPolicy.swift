//
//  EncryptedMediaTransportPolicy.swift
//  MossClientNet
//

/// Underlying transport policy for the encrypted media download pipeline.
public enum EncryptedMediaTransportPolicy {
    /// Requests ciphertext directly with URLSession.
    case directURLSession
    /// Caches ciphertext with KTVHTTPCache, then reads from the cache.
    case ktvCipherCache
}
