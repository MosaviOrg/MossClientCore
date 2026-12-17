//
//  ImageTool.swift
//  MossClientNet
//

import Foundation
import UIKit
import SDWebImage

public struct ImageTool {

    // MARK: - Image cache

    /// Checks whether a remote image already has a disk cache.
    public static func imageCacheExists(imageUrl: URL) -> Bool {
        let cacheKey = SDWebImageManager.shared.cacheKey(for: imageUrl)
        let exists = SDImageCache.shared.diskImageDataExists(withKey: cacheKey)
        return exists
    }

    /// Returns the disk cache path for a remote image, without checking whether the file exists.
    public static func imageCachePath(imageUrl: URL) -> String? {
        let cacheKey = SDWebImageManager.shared.cacheKey(for: imageUrl)
        return SDImageCache.shared.cachePath(forKey: cacheKey)
    }

    public typealias PreloadCompletionBlock = ((UIImage?, Error?, Bool, URL?) -> Void)

    /// Loads a remote image and passes through the completion callback; a nil URL follows SDWebImage's handling.
    public static func loadWebImage(imageUrl: URL?, completion: PreloadCompletionBlock? = nil) {
        SDWebImageManager.shared.loadImage(
            with: imageUrl, progress: nil
        ) { image, _, error, _, finished, url in
            completion?(image, error, finished, url)
        }
    }

    // MARK: - File type

    static let gifMimeType = "image/gif"

    /// Reads a few file header bytes to avoid relying solely on the extension to determine the real image type.
    static func mimeType(from url: URL) throws -> String? {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }

        let header = handle.readData(ofLength: 12)
        if isGIF(header) {
            return gifMimeType
        }
        return nil
    }

    private static func isGIF(_ data: Data) -> Bool {
        let gif87a = Data([0x47, 0x49, 0x46, 0x38, 0x37, 0x61])
        let gif89a = Data([0x47, 0x49, 0x46, 0x38, 0x39, 0x61])
        return data.starts(with: gif87a) || data.starts(with: gif89a)
    }
}
