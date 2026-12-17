//
//  S3PresignedUploader.swift
//  MossClientNet
//

import Foundation

/// S3 Presigned URL uploader
/// Used to PUT part data directly to S3
class S3PresignedUploader {

    enum S3UploadError: LocalizedError {
        case invalidURL
        case uploadFailed(statusCode: Int, message: String)
        case networkError(Error)

        var errorDescription: String? {
            switch self {
            case .invalidURL:
                return "Invalid presigned URL"
            case .uploadFailed(let statusCode, let message):
                return "S3 upload failed with status \(statusCode): \(message)"
            case .networkError(let error):
                return "Network error: \(error.localizedDescription)"
            }
        }
    }

    private let session: URLSession

    init(session: URLSession = .shared) {
        self.session = session
    }

    /// Uploads a part to an S3 Presigned URL
    /// - Parameters:
    ///   - url: S3 Presigned URL
    ///   - data: Part data
    func uploadPart(url: String, data: Data) async throws {
        guard let requestURL = URL(string: url) else {
            throw S3UploadError.invalidURL
        }

        var request = URLRequest(url: requestURL)
        request.httpMethod = "PUT"
        request.httpBody = data

        do {
            let (_, response) = try await session.data(for: request)

            guard let httpResponse = response as? HTTPURLResponse else {
                throw S3UploadError.uploadFailed(statusCode: -1, message: "Invalid response")
            }

            guard httpResponse.statusCode == 200 else {
                throw S3UploadError.uploadFailed(
                    statusCode: httpResponse.statusCode,
                    message: "HTTP \(httpResponse.statusCode)"
                )
            }
        } catch let error as S3UploadError {
            throw error
        } catch let error as CancellationError {
            throw error
        } catch {
            throw S3UploadError.networkError(error)
        }
    }
}
