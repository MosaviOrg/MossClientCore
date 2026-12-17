//
//  EncryptedMediaPathBuilder.swift
//  MossClientNet
//

import Foundation
import UniformTypeIdentifiers

/// Builds URLs, file names, and MIME information for the encrypted file download pipeline.
public enum EncryptedMediaPathBuilder {
    public static func downloadURL(from plaintext: String) -> URL? {
        if plaintext.hasPrefix("/") {
            return URL(string: NetworkEnvironment.baseURL.absoluteString + plaintext)
        }
        return URL(string: plaintext)
    }

    public static func fileName(from plaintext: String) -> String {
        let sanitizedPath =
            plaintext
            .components(separatedBy: "?").first?
            .components(separatedBy: "#").first ?? plaintext
        let fileName = (sanitizedPath as NSString).lastPathComponent
        return fileName.isEmpty ? UUID().uuidString : fileName
    }

    public static func mimeType(from plaintext: String) -> String {
        let fileName = fileName(from: plaintext)
        let pathExtension = URL(fileURLWithPath: fileName).pathExtension
        if let contentType = UTType(filenameExtension: pathExtension) {
            return contentType.identifier
        }
        return "application/octet-stream"
    }
}
