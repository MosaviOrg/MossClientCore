//
//  EncryptBodyPlugin.swift
//  MossClientNet
//

import Alamofire
import Foundation
import MossClientCore
import MossKit
import MossNostrKit
import Moya

public protocol EncryptingBodyTargetType: TargetType {
    var shouldEncrypt: Bool { get }
}

/// Why a body could not be encrypted or decrypted.
///
/// Request side: the request is not sent; the caller receives `MoyaError.underlying(EncryptBodyPluginError, nil)`.
/// Response side: a response that carries the key header but cannot be decrypted is never handed on as-is; the caller
/// receives `MoyaError.underlying(EncryptBodyPluginError, response)`, where `response` is the undecrypted response.
public enum EncryptBodyPluginError: String, Error, Equatable {
    case missingPrivateKey = "missing-private-key"
    case missingBotPubkey = "missing-bot-pubkey"
    case keyGenerationFailed = "key-generation-failed"
    case keyEncryptionFailed = "key-encryption-failed"
    case bodyEncryptionFailed = "body-encryption-failed"
    case responseKeyDecryptionFailed = "response-key-decryption-failed"
    case invalidResponseBody = "invalid-response-body"
    case responseBodyDecryptionFailed = "response-body-decryption-failed"
}

public struct EncryptBodyPlugin: PluginType, NIP44v2Encrypting {
    /// Encryption key header.
    public static let encryptedKeyHeaderField = "X-Content-ek"

    /// Requests that fail encryption are rewritten to this scheme; URLSession rejects it as an unsupported URL
    /// without opening a network connection.
    static let blockedRequestScheme = "moss-encrypt-blocked"

    private let botPubkey: () -> String?
    private let makeKey: () throws -> Data

    public init() {
        self.init(
            botPubkey: { BotPubkeyCache.shared.getPubkey() },
            makeKey: { try SecureRandom.data(count: 32) }
        )
    }

    init(
        botPubkey: @escaping () -> String?,
        makeKey: @escaping () throws -> Data
    ) {
        self.botPubkey = botPubkey
        self.makeKey = makeKey
    }

    /// Encrypts the body before the request is sent.
    /// If any step fails for a body that must be encrypted, the request is not sent (fail-closed); it never falls back to plaintext.
    public func prepare(_ request: URLRequest, target: any TargetType) -> URLRequest {
        guard let target = target as? EncryptingBodyTargetType, target.shouldEncrypt else {
            return request
        }
        switch target.task {
        case .requestJSONEncodable, .requestCompositeData:
            do {
                return try encryptedRequest(request, target: target)
            } catch {
                let reason = (error as? EncryptBodyPluginError) ?? .bodyEncryptionFailed
                MSLogger.error(
                    "🛜🛜🛜 NetworkEnvironment: EncryptBodyPlugin prepare: Request blocked, reason: \(reason.rawValue), url path: \(target.path)",
                    category: .network
                )
                return Self.blockedRequest(from: request, reason: reason)
            }
        default:
            // Other requests have no body; the header just needs to have any value.
            guard target.privateKey != nil, botPubkey() != nil else {
                return request
            }
            var mutableRequest = request
            mutableRequest.setValue(
                Self.encryptedKeyHeaderField,
                forHTTPHeaderField: Self.encryptedKeyHeaderField
            )
            return mutableRequest
        }
    }

    /// Decrypts responses that carry the key header.
    /// A response without the header was not encrypted by the server and is passed through unchanged.
    /// If a response with the header cannot be decrypted, the result is an `EncryptBodyPluginError` failure (fail-closed);
    /// the undecrypted body is never returned as a success.
    public func process(
        _ result: Result<Moya.Response, MoyaError>,
        target: any TargetType
    ) -> Result<Moya.Response, MoyaError> {
        if let reason = Self.blockedReason(in: result) {
            return .failure(.underlying(reason, nil))
        }
        guard case let .success(response) = result,
              let encryptedKey = response.response?.value(forHTTPHeaderField: Self.encryptedKeyHeaderField) else {
            return result
        }
        do {
            return .success(try decryptedResponse(response, encryptedKey: encryptedKey, target: target))
        } catch {
            let reason = (error as? EncryptBodyPluginError) ?? .responseBodyDecryptionFailed
            let traceId = TracePlugin.getTraceId(from: response)
            MSLogger.error(
                "🛜🛜🛜 NetworkEnvironment: EncryptBodyPlugin process: Failed to decrypt response, reason: \(reason.rawValue), url path: \(target.path), traceId: \(traceId)",
                category: .network
            )
            return .failure(.underlying(reason, response))
        }
    }

    private func decryptedResponse(
        _ response: Moya.Response,
        encryptedKey: String,
        target: any TargetType
    ) throws -> Moya.Response {
        guard let privKey = target.privateKey else {
            throw EncryptBodyPluginError.missingPrivateKey
        }
        guard let pubkeyB = botPubkey() else {
            throw EncryptBodyPluginError.missingBotPubkey
        }
        // The body is the base64 text of the AES ciphertext.
        guard let encryptedBodyString = String(data: response.data, encoding: .utf8),
              let encryptedBodyData = Data(base64Encoded: encryptedBodyString) else {
            throw EncryptBodyPluginError.invalidResponseBody
        }
        // Decrypt the AES key with NIP44v2.
        let aesKeyBytes: [UInt8]
        do {
            aesKeyBytes = try decryptWithBytes(
                payload: encryptedKey,
                privateKeyA: privKey,
                publicKeyB: pubkeyB
            )
        } catch {
            throw EncryptBodyPluginError.responseKeyDecryptionFailed
        }
        // Decrypt the response body with AES.
        let decryptedBodyData: Data
        do {
            decryptedBodyData = try AESCBC.decrypt(
                encryptedBodyData,
                using: Data(aesKeyBytes),
                initializationVector: Data(
                    aesKeyBytes.prefix(AESCBC.initializationVectorSize)
                )
            )
        } catch {
            throw EncryptBodyPluginError.responseBodyDecryptionFailed
        }
        return Response(
            statusCode: response.statusCode,
            data: decryptedBodyData,
            request: response.request,
            response: response.response
        )
    }

    private func encryptedRequest(
        _ request: URLRequest,
        target: EncryptingBodyTargetType
    ) throws -> URLRequest {
        guard let privKey = target.privateKey else {
            throw EncryptBodyPluginError.missingPrivateKey
        }
        guard let pubkeyB = botPubkey() else {
            throw EncryptBodyPluginError.missingBotPubkey
        }
        // Generate a random AES key.
        let key: Data
        do {
            key = try makeKey()
        } catch {
            throw EncryptBodyPluginError.keyGenerationFailed
        }
        // Encrypt the AES key with NIP44v2 for the request header.
        let encryptedKey: String
        do {
            encryptedKey = try encryptWithBytes(
                plaintext: key,
                privateKeyA: privKey,
                publicKeyB: pubkeyB
            )
        } catch {
            throw EncryptBodyPluginError.keyEncryptionFailed
        }

        var mutableRequest = request
        // Encrypt the request body with AES.
        if let body = request.httpBody {
            do {
                mutableRequest.httpBody = try AESCBC.encrypt(
                    body,
                    using: key,
                    initializationVector: Data(
                        key.prefix(AESCBC.initializationVectorSize)
                    )
                ).base64EncodedData()
            } catch {
                throw EncryptBodyPluginError.bodyEncryptionFailed
            }
        }
        mutableRequest.setValue(encryptedKey, forHTTPHeaderField: Self.encryptedKeyHeaderField)
        return mutableRequest
    }

    /// Drops the body and key header and replaces the URL with an unsendable sentinel whose host names the reason.
    static func blockedRequest(from request: URLRequest, reason: EncryptBodyPluginError) -> URLRequest {
        var blocked = request
        blocked.url = URL(string: "\(blockedRequestScheme)://\(reason.rawValue)")
        blocked.httpBody = nil
        blocked.httpBodyStream = nil
        blocked.setValue(nil, forHTTPHeaderField: encryptedKeyHeaderField)
        return blocked
    }

    static func blockedReason(in result: Result<Moya.Response, MoyaError>) -> EncryptBodyPluginError? {
        switch result {
        case .success(let response):
            return blockedReason(from: response.request?.url)
        case .failure(let error):
            if let reason = blockedReason(from: error.response?.request?.url) {
                return reason
            }
            return blockedReason(in: error)
        }
    }

    private static func blockedReason(in error: Error) -> EncryptBodyPluginError? {
        if let reason = error as? EncryptBodyPluginError {
            return reason
        }
        if let moyaError = error as? MoyaError {
            if case let .underlying(underlying, _) = moyaError {
                return blockedReason(in: underlying)
            }
            return nil
        }
        if let afError = error as? AFError {
            return afError.underlyingError.flatMap { blockedReason(in: $0) }
        }
        let nsError = error as NSError
        return blockedReason(from: nsError.userInfo[NSURLErrorFailingURLErrorKey] as? URL)
    }

    private static func blockedReason(from url: URL?) -> EncryptBodyPluginError? {
        guard let url, url.scheme == blockedRequestScheme else {
            return nil
        }
        return EncryptBodyPluginError(rawValue: url.host ?? "") ?? .bodyEncryptionFailed
    }
}
