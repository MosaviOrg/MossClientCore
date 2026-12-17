//
//  MossApiResponse.swift
//  MossClientNet
//

import Foundation

struct MossApiResponse<T: Codable>: Codable {
    let code: Int
    let msg: String
    let data: T?

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        code = try container.decode(Int.self, forKey: .code)
        msg = try container.decode(String.self, forKey: .msg)

        guard code == 0 else {
            data = nil
            return
        }

        do {
            data = try container.decodeIfPresent(T.self, forKey: .data)
        } catch {
            if let value = try? container.decodeIfPresent([String: String].self, forKey: .data),
               value.isEmpty {
                throw ApiServiceError.emptyResponseData
            }
            throw ApiServiceError.parseError(error)
        }
    }
}

struct MossApiEmptyDataResponse: Codable {
    let code: Int
    let msg: String
}
