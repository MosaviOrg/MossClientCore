//
//  MediaBundleUploader.swift
//  MossClientNet
//

import AVFoundation
import Foundation
import MossKit
import SDWebImage
import UIKit

/// Media type of a single bundle upload.
/// image means main image + thumbnail; video means main video + cover.
enum MediaBundleUploadKind {
    case image
    case video
}

/// Manages auxiliary resource generation and unified progress in the composite upload of a single image/video message.
/// The actual file uploads are performed by the plaintext or encrypted subclasses.
class MediaBundleUploader {
    private static let attachmentTargetShortSide: CGFloat = 320
    private static let attachmentTargetBytes = 100 * 1024

    /// Media type of the current bundle, which determines whether a thumbnail or a cover is generated.
    let kind: MediaBundleUploadKind

    /// Aggregated progress exposed externally, in the range 0.0 ~ 1.0.
    /// The main resource always accounts for 90% and the auxiliary resource for 10%.
    var onProgress: ((Double) -> Void)?

    init(kind: MediaBundleUploadKind) {
        self.kind = kind
    }

    /// Determines whether the current bundle needs to generate and upload an auxiliary resource.
    /// GIF images have no separate thumbnail; the extension is checked first, and for non-gif extensions the file header is read as a fallback.
    func shouldUploadAttachment(for sourceURL: URL) throws -> Bool {
        switch kind {
        case .video:
            return true
        case .image:
            if sourceURL.pathExtension.lowercased() == "gif" {
                return false
            }
            return try ImageTool.mimeType(from: sourceURL) != ImageTool.gifMimeType
        }
    }

    /// Generates a thumbnail or cover based on the media type.
    func generateAttachment(from sourceURL: URL) throws -> URL {
        switch kind {
        case .image:
            return try generateThumbnail(from: sourceURL)
        case .video:
            return try generateVideoCover(from: sourceURL)
        }
    }

    /// Generates the display file name of the auxiliary resource; the server still uses `<main_file_id>_thumb` as the fileId.
    func attachmentDisplayName(sourceURL: URL, attachmentURL: URL) -> String {
        let attachmentExtension = attachmentURL.pathExtension.isEmpty ? "jpg" : attachmentURL.pathExtension
        return sourceURL.deletingPathExtension().lastPathComponent + "_thumb." + attachmentExtension
    }

    /// Deletes the temporary thumbnail or cover file generated during upload.
    func cleanupTempFile(_ url: URL) {
        try? FileManager.default.removeItem(at: url)
    }

    /// Checks whether the current Swift Task has received a cancellation signal.
    func checkCancelled() throws {
        if Task.isCancelled {
            throw FileUploadError.cancelled
        }
    }

    /// Generates an image thumbnail.
    /// The short side is at most 320, and the output is always a jpeg of about 100KB.
    private func generateThumbnail(from url: URL) throws -> URL {
        guard let image = UIImage(contentsOfFile: url.path) else {
            throw FileUploadError.invalidMedia
        }

        let data = try compressedAttachmentData(from: image)
        return try writeTempFile(data: data, fileName: url.deletingPathExtension().lastPathComponent + "_thumb", ext: "jpg")
    }

    /// Generates a video cover image.
    /// Currently takes the first frame at 0 seconds; the short side is at most 320, and the output is always a jpeg of about 100KB.
    private func generateVideoCover(from url: URL) throws -> URL {
        let asset = AVAsset(url: url)
        let imageGenerator = AVAssetImageGenerator(asset: asset)
        imageGenerator.appliesPreferredTrackTransform = true

        let time = CMTime(seconds: 0, preferredTimescale: 600)
        let cgImage = try imageGenerator.copyCGImage(at: time, actualTime: nil)
        let image = UIImage(cgImage: cgImage)
        let data = try compressedAttachmentData(from: image)
        return try writeTempFile(data: data, fileName: url.deletingPathExtension().lastPathComponent + "_thumb", ext: "jpg")
    }

    /// Compresses the image/video cover auxiliary resource; scales down proportionally when the short side exceeds the limit, and never upscales small images.
    private func compressedAttachmentData(from image: UIImage) throws -> Data {
        let outputImage = try resizedAttachmentImage(from: image)
        let options = [
            SDImageCoderOption.encodeMaxFileSize: Self.attachmentTargetBytes
        ]
        guard let data = SDImageCodersManager.shared.encodedData(
            with: outputImage,
            format: SDImageFormat.JPEG,
            options: options
        ) else {
            throw FileUploadError.invalidMedia
        }
        return data
    }

    /// Computes the target size of the auxiliary resource and scales it with SDWebImage.
    private func resizedAttachmentImage(from image: UIImage) throws -> UIImage {
        let size = image.size
        guard size.width > 0, size.height > 0 else {
            throw FileUploadError.invalidMedia
        }

        let shortSide = min(size.width, size.height)
        guard shortSide > Self.attachmentTargetShortSide else {
            return image
        }

        let scale = Self.attachmentTargetShortSide / shortSide
        let targetSize = CGSize(
            width: max(floor(size.width * scale), 1),
            height: max(floor(size.height * scale), 1)
        )
        guard let resizedImage = image.sd_resizedImage(with: targetSize, scaleMode: .fill) else {
            throw FileUploadError.invalidMedia
        }
        return resizedImage
    }

    /// Writes the generated thumbnail/cover to a temporary file for the subclass to upload.
    private func writeTempFile(data: Data, fileName: String, ext: String) throws -> URL {
        let tempURL = try FileManager.default.uniqueTemporaryFileURL(
            inDirectoryNamed: "media_bundle_upload",
            fileName: fileName,
            pathExtension: ext
        )
        try data.write(to: tempURL)
        return tempURL
    }
}

/// Aggregated progress state of a composite upload.
/// The main resource always accounts for 90% and the auxiliary resource for 10%.
actor ProgressState {
    /// Upload progress of the main resource, in the range 0.0 ~ 1.0.
    private var mainProgressValue: Double = 0
    /// Completion flag of the auxiliary resource.
    /// Intermediate progress of the auxiliary resource is not tracked; it is set to 1 only on success.
    private var attachmentProgressValue: Double = 0

    /// Computes the final overall progress exposed externally.
    /// The main resource contributes at most 0.9 when complete; the auxiliary resource adds the last 0.1 once complete.
    var progress: Double {
        let completedMain = mainProgressValue * 0.9
        let attachmentUnits = attachmentProgressValue * 0.1
        return min(completedMain + attachmentUnits, 1)
    }

    /// Updates the main resource progress.
    func setMainProgress(_ progress: Double) {
        mainProgressValue = progress
    }

    /// Marks the auxiliary resource as complete.
    func setAttachmentProgress(_ progress: Double) {
        attachmentProgressValue = progress
    }
}
