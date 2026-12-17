//
//  GatewayWebSocketResponseData.swift
//  MossClientNet
//

import Foundation
import MossClientCore
import MossKit
import MossNostrKit

public struct GatewayWebSocketResponseData {
    let category: GatewayWebSocketResponseCategory
    /// data may be JSON Data or an encrypted string
    let data: Any?
    let encryptKey: String?
}

extension GatewayWebSocketResponseData: NIP44v2Encrypting {
    enum DecryptDataError: Error {
        case invalidData
        case missingEncryptKey
    }

    /// Whether it is encrypted
    public var isEncrypted: Bool {
        return encryptKey != nil
    }

    /// Decodes data directly into struct T
    public func parseData<T: Decodable>() throws -> T {
        guard let data = data as? Data else {
            throw DecryptDataError.invalidData
        }
        let decoder = JSONDecoder()
        let object = try decoder.decode(T.self, from: data)
        return object
    }

    /// Converts data directly into a string; useful for inspecting raw data while debugging
    public func toString() -> String? {
        if let data = data as? Data {
            let str = String(data: data, encoding: .utf8)
            return str
        }
        return nil
    }

    /// Decrypts data and decodes it into struct T
    public func decryptData<T: Decodable>(privateKeyA: String, publicKeyB: String) throws -> T {
        // Convert the data string into a base64-decoded Data object
        guard let dataString = data as? String,
              let encryptedBase64Data = Data(base64Encoded: dataString) else {
            throw DecryptDataError.invalidData
        }

        guard let encryptKey else {
            throw DecryptDataError.missingEncryptKey
        }
        do {
            // Decrypt the AES key with nip44v2
            let aesKeyBytes = try decryptWithBytes(
                payload: encryptKey,
                privateKeyA: privateKeyA,
                publicKeyB: publicKeyB
            )
            // Decrypt with AES
            let decryptedData = try AESCBC.decrypt(
                encryptedBase64Data,
                using: Data(aesKeyBytes),
                initializationVector: Data(
                    aesKeyBytes.prefix(AESCBC.initializationVectorSize)
                )
            )

            // Decode into struct T
            let decoder = JSONDecoder()
            let object = try decoder.decode(T.self, from: decryptedData)

            return object
        } catch {
            MSLogger.error(
                "🛜🛜🛜 NetworkEnvironment: GatewayWebSocketResponseData decryptData: Failed to decrypt data, error: \(error)",
                category: .network
            )
            throw error
        }
    }
}
