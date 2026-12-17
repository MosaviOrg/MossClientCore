//
//  GatewayWebSocketResponse.swift
//  MossClientNet
//

import Foundation
import MossKit

enum GatewayWebSocketResponseCategory: String, Codable {
    case moments
    case groupChat = "group-chat"
    case channelChat = "channel-chat"
    /// Downstream event from the call service.
    case callService = "callsvc"
}

enum GatewayWebSocketResponse {
    case momentsNotification(data: GatewayWebSocketResponseData)
    case groupChatNotification(data: GatewayWebSocketResponseData)
    case channelChatNotification(data: GatewayWebSocketResponseData)
    case callServiceNotification(data: GatewayWebSocketResponseData)

    init(category: GatewayWebSocketResponseCategory, data: Any?, encryptKey: String?) {
        let result = GatewayWebSocketResponseData(category: category, data: data, encryptKey: encryptKey)

        switch category {
        case .moments:
            self = .momentsNotification(data: result)
        case .groupChat:
            self = .groupChatNotification(data: result)
        case .channelChat:
            self = .channelChatNotification(data: result)
        case .callService:
            self = .callServiceNotification(data: result)
        }
    }

    init(with data: Data) throws {
        let decoder = JSONDecoder()
        // First try to parse the response as a plain string
        // This is usually an encrypted message
        if let pureStringResponse = try? decoder.decode(GatewayWebSocketStringResponse.self, from: data) {
            self = GatewayWebSocketResponse(
                category: pureStringResponse.category,
                data: pureStringResponse.data,
                encryptKey: pureStringResponse.encryptKey
            )
            return
        }

        // Parse as a generic JSON object
        let genericResponse = try decoder.decode(GatewayWebSocketGenericResponse<AnyCodable>.self, from: data)
        if let data = genericResponse.data {
            // Convert to JSON Data
            let encoder = JSONEncoder()
            let jsonData = try encoder.encode(data)

            self = GatewayWebSocketResponse(
                category: genericResponse.category,
                data: jsonData,
                encryptKey: nil
            )
            return
        }

        throw DecodingError.dataCorrupted(
            DecodingError.Context(
                codingPath: [],
                debugDescription: "GatewayWebSocketResponse Invalid JSON data: \(String(describing: data))"
            )
        )
    }
}

private struct GatewayWebSocketStringResponse: Decodable {
    let category: GatewayWebSocketResponseCategory
    let data: String?
    let encryptKey: String?

    enum CodingKeys: String, CodingKey {
        case category
        case data
        case encryptKey = "encrypt_key"
    }
}

private struct GatewayWebSocketGenericResponse<T: Decodable>: Decodable {
    let category: GatewayWebSocketResponseCategory
    let data: T?
}
