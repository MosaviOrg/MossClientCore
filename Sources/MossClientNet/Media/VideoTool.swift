//
//  VideoTool.swift
//  MossClientNet
//

import SDWebImage
import MossClientCore
import MossKit
import AVFoundation
import UIKit

public final class VideoTool {

    /// Checks whether the video cover cache exists.
    public static func videoCoverCacheExists(
        localPathURL: URL?,
        videoURL: URL?
    ) -> Bool {
        guard let videoCoverCachePath = videoCoverCachePathURL(localPathURL: localPathURL, videoURL: videoURL)?.path else {
            return false
        }
        return FileManager.default.fileExists(atPath: videoCoverCachePath)
    }

    /// Returns the video cover cache path.
    public static func videoCoverCachePathURL(
        localPathURL: URL?,
        videoURL: URL?
    ) -> URL? {
        guard let key = videoCoverCacheKey(localPathURL: localPathURL, videoURL: videoURL),
              let cachePath = coverImageCache.cachePath(forKey: key) else {
            return nil
        }
        return URL(fileURLWithPath: cachePath)
    }

    /// Prefers an existing cover and local video; remote videos are read through the unified resource signing entry point.
    public static func fetchVideoCover(
        localPathURL: URL?,
        videoURL: URL?,
        completion: @escaping (UIImage?) -> Void = { _ in }
    ) {
        guard let key = videoCoverCacheKey(localPathURL: localPathURL, videoURL: videoURL) else {
            completion(nil)
            return
        }
        if videoCoverCacheExists(localPathURL: localPathURL, videoURL: videoURL) {
            // Return directly when a cache exists.
            completion(coverImageCache.imageFromCache(forKey: key))
            return
        }
        if let localPathURL, localFileExists(localPathURL: localPathURL) {
            // Generate the cover from a local video.
            let asset = AVAsset(url: localPathURL)
            generateAndCacheThumbnail(asset: asset, key: key, completion: completion)
        } else if let videoURL {
            // Generate the cover from a remote video.
            let asset: AVAsset
            if let headers = RemoteResourceRequestSigner.signedHeaders(url: videoURL) {
                // Gateway remote videos need business signature headers to generate a cover.
                asset = AVURLAsset(
                    url: videoURL,
                    options: ["AVURLAssetHTTPHeaderFieldsKey": headers]
                )
            } else {
                asset = AVAsset(url: videoURL)
            }
            generateAndCacheThumbnail(asset: asset, key: key, completion: completion)
        }
    }

    // MARK: - Playback

    /// Plays through the KTV local proxy once the signature headers are obtained; otherwise keeps a direct connection.
    public static func signedPlayerItem(url: URL) -> AVPlayerItem {
        guard let headers = RemoteResourceRequestSigner.signedHeaders(url: url) else {
            MSLogger.error("🛜🛜🛜 NetworkEnvironment: PhotoBrowserVideoCell signedPlayerItem failed: missing signed headers", category: .network)
            return AVPlayerItem(url: url)
        }
        let asset = AVURLAsset(
            url: ktvCacheService.proxyURL(url: url),
            options: ["AVURLAssetHTTPHeaderFieldsKey": headers]
        )
        return AVPlayerItem(asset: asset)
    }

    // MARK: - Private Methods

    private static func videoCoverCacheKey(
        localPathURL: URL? = nil,
        videoURL: URL? = nil
    ) -> String? {
        if let localPathURL, localFileExists(localPathURL: localPathURL) {
            // Local videos keep using the file name as the cache key.
            return localPathURL.lastPathComponent
        } else if let videoURL {
            return SDWebImageManager.shared.cacheKey(for: videoURL)
        }
        return nil
    }

    private static func localFileExists(localPathURL: URL?) -> Bool {
        guard let localPath = localPathURL?.path else {
            return false
        }
        return FileManager.default.fileExists(atPath: localPath)
    }

    private static func generateAndCacheThumbnail(
        asset: AVAsset,
        key: String,
        completion: @escaping (UIImage?) -> Void = { _ in }
    ) {
        asset.generateThumbnail { image in
            guard let image else {
                completion(nil)
                return
            }
            // Save the generated cover.
            coverImageCache.store(image, forKey: key, completion: {
                completion(image)
            })
        }
    }

    private static let coverImageCacheNamespace = "VideoCoverCache"
    /// Separate cache namespace for video covers.
    private static var coverImageCache: SDImageCache {
        return SDImageCache.init(namespace: coverImageCacheNamespace)
    }
}
