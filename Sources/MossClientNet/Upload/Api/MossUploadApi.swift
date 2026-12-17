//
//  MossUploadApi.swift
//  MossClientNet
//

import Moya

/// Presigned multipart upload API.
final class MossUploadApi: MossApiTarget {
    enum ApiType {
        case checkUpload(params: UploadCheckParameters)
        case initUpload(params: UploadInitParameters)
        case completeUpload(params: UploadCompleteParameters)
    }

    let type: ApiType

    init(type: ApiType) {
        self.type = type
    }

    override var path: String {
        switch type {
        case .checkUpload:
            return "/api/v2/upload/check"
        case .initUpload:
            return "/api/v2/upload/init"
        case .completeUpload:
            return "/api/v2/upload/complete"
        }
    }

    override var method: Moya.Method {
        .post
    }

    override var task: Moya.Task {
        switch type {
        case .checkUpload(let params):
            return .requestJSONEncodable(params)
        case .initUpload(let params):
            return .requestJSONEncodable(params)
        case .completeUpload(let params):
            return .requestJSONEncodable(params)
        }
    }
}
