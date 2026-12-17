//
//  PlainMultipartPlanBuilder.swift
//  MossClientNet
//

import Foundation

/// Local read plan for a single plaintext upload part.
struct PlainMultipartPartPlan {
    let partNumber: Int
    let offset: UInt64
    let length: UInt64
}

/// Generates the plaintext multipart upload plan from the original file size.
struct PlainMultipartPlanBuilder {
    private let uploadPartSize: UInt64

    init(uploadPartSize: UInt64) {
        self.uploadPartSize = uploadPartSize
    }

    /// Splits the original file bytes by upload part size, without inserting an encryption header.
    func buildPlans(fileSize: UInt64) -> [PlainMultipartPartPlan] {
        var plans: [PlainMultipartPartPlan] = []
        var offset: UInt64 = 0

        while offset < fileSize {
            let length = min(uploadPartSize, fileSize - offset)
            plans.append(PlainMultipartPartPlan(partNumber: plans.count + 1, offset: offset, length: length))
            offset += length
        }

        if plans.isEmpty {
            plans.append(PlainMultipartPartPlan(partNumber: 1, offset: 0, length: 0))
        }

        return plans
    }
}
