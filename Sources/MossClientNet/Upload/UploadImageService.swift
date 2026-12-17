//
//  UploadImageService.swift
//  MossClientNet
//

import Foundation
import MossClientCore
import MossKit
import MossNostrKit
import SDWebImage

private let UploadImageCacheFolderName = "image_upload_cache"
public enum UploadImageError: Error {
    case invalidKeyPair
    case invalidImage
    case invalidImagePath
    case saveDisk
    case compressFailed
    case uploadFailed
    case fileIOError
}

/// Provides an image upload service based on `UploadApi`
public protocol UploadImageService {
    // Common
    var uploadKeyPair: KeyPair? { get }
    // Save
    var uploadImage: UIImage? { get }
    // Upload
    var uploadImagePath: URL? { get }
}

public extension UploadImageService {

    var uploadImage: UIImage? { nil }
    var uploadImagePath: URL? { nil }

    // MARK: - Async

    func saveImageAndUpload(image: UIImage) async -> Result<URL, UploadImageError> {
        let saveResult = await saveImageToDisk(image: image)
        switch saveResult {
        case .success(let filePath):
            return await uploadImage(imagePath: filePath)
        case .failure:
            return .failure(.saveDisk)
        }
    }

    /// Uses SDWebImage to compress the image and convert it to WebP, named `UUID().uuidString.webp`, and saves it in the `image_upload_cache` folder under the Caches directory.
    /// Suitable for scenarios that do not require high image clarity, such as avatars and background images.
    func saveImageToDisk(image: UIImage) async -> Result<URL, UploadImageError> {
        let fileManager = FileManager.default
        guard let cachesDirectory = fileManager.urls(for: .cachesDirectory, in: .userDomainMask).first else {
            MSLogger.error("saveImageToDisk Error: Unable to access caches directory", category: .network)
            return .failure(.fileIOError)
        }
        let imageCacheFolder = cachesDirectory.appendingPathComponent(UploadImageCacheFolderName)
        // Create folder
        if !fileManager.fileExists(atPath: imageCacheFolder.path) {
            do {
                try fileManager.createDirectory(at: imageCacheFolder, withIntermediateDirectories: true)
            } catch {
                MSLogger.error("saveImageToDisk Error create folder: \(error)", category: .network)
                return .failure(.fileIOError)
            }
        }

        let fileName = UUID().uuidString + ".webp"
        let filePath = imageCacheFolder.appendingPathComponent(fileName)

        guard let imageData = image.sd_imageData(as: SDImageFormat.webP, compressionQuality: 0.7) else {
            MSLogger.error("saveImageToDisk Error: Unable to convert image to WebP data", category: .network)
            return .failure(.compressFailed)
        }

        do {
            try imageData.write(to: filePath)
            MSLogger.info("saveImageToDisk success filePath: \(filePath)", category: .network)
            return .success(filePath)
        } catch {
            MSLogger.error("saveImageToDisk Error write: \(error)", category: .network)
            return .failure(.saveDisk)
        }
    }

    /// Uploads an image asynchronously
    func uploadImage(imagePath: URL) async -> Result<URL, UploadImageError> {
        guard let uploadKeyPair else {
            MSLogger.error("uploadImage Error: keyPair is nil", category: .network)
            return .failure(.invalidKeyPair)
        }
        do {
            let fileURL = try await uploadPlainImage(fileURL: imagePath, keyPair: uploadKeyPair)
            return .success(fileURL)
        } catch {
            MSLogger.error("uploadImage Error: \(error)", category: .network)
            return .failure(.uploadFailed)
        }
    }

    // MARK: - Sync

    typealias UploadImageCompletionBlock = ((Result<URL, UploadImageError>) -> Void)

    /// Saves an image locally asynchronously
    /// Uses SDWebImage to compress the image and convert it to WebP, named `publicKeyHex.webp`, and saves it in the `image_upload_cache` folder under the Caches directory.
    /// Suitable for scenarios that do not require high image clarity, such as avatars and background images.
    /// - Parameter completion: The local image file URL
    func saveImageToDisk(completion: @escaping UploadImageCompletionBlock) {
        DispatchQueue.global(qos: .default).async {
            let fileManager = FileManager.default
            guard let cachesDirectory = fileManager.urls(for: .cachesDirectory, in: .userDomainMask).first else {
                MSLogger.error("saveImageToDisk Error: Unable to access caches directory", category: .network)
                completion(.failure(.fileIOError))
                return
            }
            guard let keyPair = uploadKeyPair else {
                MSLogger.error("saveImageToDisk Error: keyPair is nil", category: .network)
                completion(.failure(.invalidKeyPair))
                return
            }
            guard let uploadImage else {
                MSLogger.error("saveImageToDisk Error: uploadImage is nil", category: .network)
                completion(.failure(.invalidImage))
                return
            }
            let imageCacheFolder = cachesDirectory.appendingPathComponent(UploadImageCacheFolderName)
            // Create folder
            if !fileManager.fileExists(atPath: imageCacheFolder.path) {
                do {
                    try fileManager.createDirectory(at: imageCacheFolder, withIntermediateDirectories: true)
                } catch {
                    MSLogger.error("saveImageToDisk Error create folder: \(error)", category: .network)
                    completion(.failure(.fileIOError))
                }
            }

            let fileName = keyPair.publicKeyHex + ".webp"
            let filePath = imageCacheFolder.appendingPathComponent(fileName)

            guard let imageData = uploadImage.sd_imageData(as: SDImageFormat.webP, compressionQuality: 0.7) else {
                MSLogger.error("saveImageToDisk Error: Unable to convert image to WebP data", category: .network)
                completion(.failure(.compressFailed))
                return
            }

            do {
                try imageData.write(to: filePath)
                MSLogger.info("saveImageToDisk success filePath: \(filePath)", category: .network)
                completion(.success(filePath))
            } catch {
                MSLogger.error("saveImageToDisk Error write: \(error)", category: .network)
                completion(.failure(.saveDisk))
            }
        }
    }

    /// Uploads an image asynchronously
    func uploadImage(completion: @escaping UploadImageCompletionBlock) {
        guard let uploadImagePath else {
            MSLogger.error("uploadImage Error: uploadImagePath is nil", category: .network)
            completion(.failure(.invalidImagePath))
            return
        }
        guard let uploadKeyPair else {
            MSLogger.error("uploadImage Error: keyPair is nil", category: .network)
            completion(.failure(.invalidKeyPair))
            return
        }
        Task {
            do {
                let fileURL = try await uploadPlainImage(fileURL: uploadImagePath, keyPair: uploadKeyPair)
                completion(.success(fileURL))
            } catch {
                MSLogger.error("uploadImage Error: \(error)", category: .network)
                completion(.failure(.uploadFailed))
            }
        }
    }

    /// Uploads the image via plaintext S3 multipart upload and converts it to a full URL before saving business data.
    /// During registration, uploads directly with the caller-provided user key without modifying the current account's global configuration.
    private func uploadPlainImage(fileURL: URL, keyPair: KeyPair) async throws -> URL {
        let configuration = try FileUploadEnvironment.requiredConfiguration()
        let preparedAsset = try PlainUploadPreparedAsset.prepare(
            fileURL: fileURL,
            configuration: configuration
        )
        let uploader = PlainMultipartUploader(
            .init(keyPair: keyPair, preparedAsset: preparedAsset)
        )
        let result = try await uploader.upload()
        let remoteURLString = RemoteResourceURLBuilder.httpURLString(result.downloadPath)
        guard let remoteURL = URL(string: remoteURLString) else {
            throw FileUploadError.missingResponseData
        }
        MSLogger.debug("uploadImage success url: \(remoteURLString)", category: .network)
        return remoteURL
    }
}
