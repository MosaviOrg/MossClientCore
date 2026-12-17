//
//  MossApiService+Upload.swift
//  MossClientNet
//

extension MossApiService {
    /// Duplicate check (instant upload).
    func checkUpload(params: UploadCheckParameters) async throws -> UploadCheckResult {
        let api = MossUploadApi(type: .checkUpload(params: params))
        return try await fetchData(api)
    }

    /// Initializes an upload or resumes an interrupted upload.
    func initUpload(params: UploadInitParameters) async throws -> UploadInitResult {
        let api = MossUploadApi(type: .initUpload(params: params))
        return try await fetchData(api)
    }

    /// Completes the upload.
    func completeUpload(params: UploadCompleteParameters) async throws -> UploadCompleteResult {
        let api = MossUploadApi(type: .completeUpload(params: params))
        return try await fetchData(api)
    }
}
