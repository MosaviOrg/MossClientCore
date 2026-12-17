//
//  EncryptedMediaLoadingRequestContext.swift
//  MossClientNet
//

import AVFoundation
import Foundation
import MossClientCore

/// Streaming response state for a single AVPlayer data request.
struct EncryptedMediaLoadingRequestContext {
    let startOffset: Int
    let requestedLength: Int
    private(set) var bytesResponded: Int = 0

    var nextRequiredOffset: Int {
        startOffset + bytesResponded
    }

    var remainingLength: Int {
        max(requestedLength - bytesResponded, 0)
    }

    var isComplete: Bool {
        bytesResponded >= requestedLength
    }

    init(startOffset: Int, requestedLength: Int) {
        self.startOffset = startOffset
        self.requestedLength = requestedLength
    }

    init(request: AVAssetResourceLoadingDataRequest, header: FileCryptoHeader) {
        let startOffset = request.currentOffset > 0 ? request.currentOffset : request.requestedOffset
        let start = Int(startOffset)
        let totalLength = Int(header.originalSize)
        guard start < totalLength else {
            self.init(startOffset: start, requestedLength: 0)
            return
        }

        let availableLength = totalLength - start
        let requestedLength = request.requestsAllDataToEndOfResource
            ? availableLength
            : min(request.requestedLength, availableLength)
        self.init(startOffset: start, requestedLength: max(requestedLength, 0))
    }

    mutating func advance(by length: Int) {
        bytesResponded += length
    }

    func responseSlice(from chunkData: Data, chunkIndex: Int, chunkSize: Int) -> Data {
        let chunkStartOffset = chunkIndex * chunkSize
        let offsetInChunk = max(nextRequiredOffset - chunkStartOffset, 0)
        let availableLength = min(remainingLength, max(chunkData.count - offsetInChunk, 0))
        guard availableLength > 0 else {
            return Data()
        }
        if offsetInChunk == 0, availableLength == chunkData.count {
            return chunkData
        }
        return chunkData.subdata(in: offsetInChunk..<(offsetInChunk + availableLength))
    }
}
