//
//  EncryptedStreamingPlayerItem.swift
//  MossClientNet
//

import AVFoundation
import Foundation
import MossClientCore

/// Encrypted streaming playback context that owns the asset and loader lifecycle.
public final class EncryptedStreamingPlayerItem {
    /// Plaintext chunk size used to estimate the initial request range; the actual decryption chunk size is taken from the file header.
    public let encryptedMediaChunkSize: UInt64
    /// Both the asset and loader must be strongly held, otherwise they are released early while AVPlayer is reading.
    private let asset: AVURLAsset
    private let loader: EncryptedMediaResourceLoader

    public init?(
        source: EncryptedMessageSource,
        transportPolicy: EncryptedMediaTransportPolicy = .directURLSession,
        encryptedMediaChunkSize: UInt64 = FileCryptoDerivation.mediaChunkSize
    ) {
        guard let customURL = URL(string: "moss-encrypted-media://\(UUID().uuidString)") else {
            return nil
        }
        let asset = AVURLAsset(url: customURL)
        let loader = EncryptedMediaResourceLoader(
            source: source,
            transportPolicy: transportPolicy,
            encryptedMediaChunkSize: encryptedMediaChunkSize
        )
        asset.resourceLoader.setDelegate(loader, queue: loader.callbackQueue)
        self.encryptedMediaChunkSize = encryptedMediaChunkSize
        self.asset = asset
        self.loader = loader
    }

    /// An AVPlayerItem can only be bound to one AVPlayer, so each playback needs a separate instance.
    public func makePlayerItem() -> AVPlayerItem {
        AVPlayerItem(asset: asset)
    }

    /// Proactively releases the plaintext chunks held by the loader when the preview cache is evicted.
    public func close() {
        asset.resourceLoader.setDelegate(nil, queue: nil)
        loader.cancelAndClearCache()
    }
}
