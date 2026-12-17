//
//  MossApiService+Cancel.swift
//  MossClientNet
//

import Moya

extension MossApiService {
    /// Cancels all pending requests in the current network environment.
    public func cancelAllRequests(completion: (@Sendable () -> Void)? = nil) {
        NetworkEnvironment.provider?.session.cancelAllRequests(completion: completion)
        queue.sync {
            requestCancellableMap.removeAll()
        }
    }

    public func cancelRequest(with reqID: String) {
        queue.sync {
            if let cancellable = requestCancellableMap[reqID] {
                cancellable.cancel()
                requestCancellableMap.removeValue(forKey: reqID)
            }
        }
    }

    func appendCancellable(_ cancellable: Cancellable, for reqID: String?) {
        guard let reqID else { return }
        queue.sync {
            requestCancellableMap[reqID] = cancellable
        }
    }

    func removeCancellable(for reqID: String?) {
        guard let reqID else { return }
        _ = queue.sync {
            requestCancellableMap.removeValue(forKey: reqID)
        }
    }
}
