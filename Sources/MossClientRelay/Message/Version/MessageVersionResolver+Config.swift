//
//  MessageVersionResolver+Config.swift
//  MOSS
//

import Foundation
import MossClientCore
import MossKit

extension MessageVersionResolver {
    // MARK: - Configuration Loading

    /// Loads the encrypted configuration file from the specified path and decrypts it.
    public func loadConfig(at url: URL, decryptKey: String) throws {
        let encryptedBase64 = try String(contentsOf: url, encoding: .utf8)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        // Use the string's UTF8 bytes directly as the key (consistent with Go's []byte(key)).
        let keyData = Data(decryptKey.utf8)
        guard let sealedData = Data(base64Encoded: encryptedBase64) else {
            throw AESGCMError.invalidSealedData
        }
        let decryptedData = try AESGCM.open(
            sealedData,
            using: keyData
        )
        guard let jsonString = String(
            data: decryptedData,
            encoding: .utf8
        ) else {
            throw NSError(
                domain: "MessageVersionResolver",
                code: 1001,
                userInfo: [
                    NSLocalizedDescriptionKey:
                        "Failed to convert decrypted data to string"
                ]
            )
        }
        guard let jsonData = jsonString.data(using: .utf8) else {
            throw NSError(
                domain: "MessageVersionResolver",
                code: 1002,
                userInfo: [NSLocalizedDescriptionKey: "Failed to convert decrypted string to data"]
            )
        }
        let decoder = JSONDecoder()
        config = try decoder.decode(MessageVersionConfig.self, from: jsonData)
        MSLogger.info(
            "MessageVersionResolver loaded config version: \(config?.version ?? "unknown")",
            category: .relay
        )
    }
}
