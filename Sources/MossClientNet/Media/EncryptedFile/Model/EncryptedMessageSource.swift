//
//  EncryptedMessageSource.swift
//  MossClientNet
//

import Foundation

/// Media semantics of an encrypted message's main resource.
public enum EncryptedMessageSourceKind {
    case image
    case video
    case voice
    case file
}

/// Minimum input required to download a single encrypted message.
public struct EncryptedMessageSource {
    public let plaintext: String
    /// The `thumbnail` path used at the message layer for encrypted image thumbnails and encrypted video covers.
    public let thumbPath: String?
    public let fileKey: Data
    public let kind: EncryptedMessageSourceKind
    /// SHA-256 of the main resource's plaintext (64 hex characters), as
    /// computed at upload time. When present, downloads of the main resource
    /// reject plaintext whose hash differs (SEC-170). It does not apply to the
    /// thumbnail, which is a separate file.
    public let fileHash: String?

    public init(
        plaintext: String,
        thumbPath: String?,
        fileKey: Data,
        kind: EncryptedMessageSourceKind,
        fileHash: String? = nil
    ) {
        self.plaintext = plaintext
        self.thumbPath = thumbPath
        self.fileKey = fileKey
        self.kind = kind
        self.fileHash = fileHash
    }

    /// Returns the expected plaintext hash for a remote path: `fileHash` for
    /// the main resource, `nil` for any other path (such as a thumbnail).
    public func expectedFileHash(forPath path: String) -> String? {
        path == plaintext ? fileHash : nil
    }

    /// A missing image thumbnail can fall back to the original image; a missing video cover must not treat the main video file as an image.
    public func imagePath(thumbnail: Bool) -> String? {
        if thumbnail {
            if let thumbPath, !thumbPath.isEmpty {
                return thumbPath
            }
            guard kind == .image else {
                return nil
            }
        }
        return plaintext
    }
}
