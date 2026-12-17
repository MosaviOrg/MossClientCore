//
//  DomainResolver.swift
//  MossClientNet
//

import CFNetwork
import Darwin
import Foundation

/// System DNS address lookup; not responsible for scheduling, throttling, or diagnostic logging.
public class DomainResolver {

    public static func resolve(domain: String, completion: @escaping ([String]) -> Void) {
        let host = CFHostCreateWithName(nil, domain as CFString).takeRetainedValue()
        CFHostStartInfoResolution(host, .addresses, nil)
        var success: DarwinBoolean = false
        if let addresses = CFHostGetAddressing(host, &success)?.takeUnretainedValue() as NSArray?, success.boolValue {
            let ips = addresses.compactMap { (data) -> String? in
                var hostname = [CChar](repeating: 0, count: Int(NI_MAXHOST))
                if let data = data as? NSData {
                    let sa = data.bytes.assumingMemoryBound(to: sockaddr.self)
                    if getnameinfo(sa, socklen_t(data.length), &hostname, socklen_t(hostname.count), nil, 0, NI_NUMERICHOST) == 0 {
                        return String(cString: hostname)
                    }
                }
                return nil
            }
            completion(ips)
        } else {
            completion([])
        }
    }
}
