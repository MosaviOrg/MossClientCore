//
//  MossApiResponse+Upload.swift
//  MossClientNet
//

/// Request parameters for POST /api/v2/upload/check.
struct UploadCheckParameters: Encodable {
    let fileId: String

    enum CodingKeys: String, CodingKey {
        case fileId = "file_id"
    }
}

/// Request parameters for POST /api/v2/upload/init.
struct UploadInitParameters: Encodable {
    let fileId: String
    let fileName: String
    let fileSize: UInt64
    let contentType: String
    let partSize: UInt64

    enum CodingKeys: String, CodingKey {
        case fileId = "file_id"
        case fileName = "file_name"
        case fileSize = "file_size"
        case contentType = "content_type"
        case partSize = "part_size"
    }
}

/// Request parameters for POST /api/v2/upload/complete.
struct UploadCompleteParameters: Encodable {
    let fileId: String

    enum CodingKeys: String, CodingKey {
        case fileId = "file_id"
    }
}

/// Response data for POST /api/v2/upload/check.
struct UploadCheckResult: Codable {
    let exists: Bool
    let downloadPath: String?

    enum CodingKeys: String, CodingKey {
        case exists
        case downloadPath = "path"
    }
}

/// Presigned URL information for a single S3 part.
struct PresignedURLInfo: Codable {
    let partNumber: Int
    let url: String
    let expiresIn: Int

    enum CodingKeys: String, CodingKey {
        case partNumber = "part_number"
        case url
        case expiresIn = "expires_in"
    }
}

/// Response data for POST /api/v2/upload/init.
struct UploadInitResult: Codable {
    let uploadId: String
    let totalParts: Int
    let partSize: UInt64
    let completedParts: [Int]?
    let presignedUrls: [PresignedURLInfo]

    enum CodingKeys: String, CodingKey {
        case uploadId = "upload_id"
        case totalParts = "total_parts"
        case partSize = "part_size"
        case completedParts = "completed_parts"
        case presignedUrls = "presigned_urls"
    }
}

/// Response data for POST /api/v2/upload/complete.
struct UploadCompleteResult: Codable {
    let downloadPath: String

    enum CodingKeys: String, CodingKey {
        case downloadPath = "path"
    }
}
