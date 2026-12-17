//
//  EncryptedMultipartUploader+Config.swift
//  MossClientNet
//

import Foundation
import MossNostrKit

extension EncryptedMultipartUploader {
    /// Upload configuration for a single upload of one physical file.
    /// Both main and auxiliary resources prepare an `UploadPreparedAsset` first; the actual upload is then performed here.
    struct Config {
        /// User key used for upload API authentication.
        let keyPair: KeyPair
        /// Upload preparation result of a single physical file.
        let preparedAsset: UploadPreparedAsset

        init(keyPair: KeyPair, preparedAsset: UploadPreparedAsset) {
            self.keyPair = keyPair
            self.preparedAsset = preparedAsset
        }
    }
}
