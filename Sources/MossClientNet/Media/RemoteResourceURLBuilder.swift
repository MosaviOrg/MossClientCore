//
//  RemoteResourceURLBuilder.swift
//  MossClientNet
//

import Foundation

/// Recognizes root-relative resource paths and completes them with the current resource domain.
public enum RemoteResourceURLBuilder {
    /// Determines whether the string starts with `/`; only checks the prefix, without validating the URL or whether the resource exists.
    public static func isRootRelativePath(_ urlString: String) -> Bool {
        return urlString.hasPrefix("/")
    }

    /// Determines whether the URL is a root-relative path based on its original string; returns false for nil.
    public static func isRootRelativePath(_ url: URL?) -> Bool {
        guard let url else {
            return false
        }
        return isRootRelativePath(url.absoluteString)
    }

    /// Prepends the resource domain to resource paths starting with `/`; other strings are returned unchanged.
    /// Reuses NetworkTool's base URL and concatenates strings directly, preserving slashes and query text.
    public static func httpURLString(_ urlString: String) -> String {
        if isRootRelativePath(urlString) {
            return NetworkTool.baseUrl + urlString
        }
        return urlString
    }

    /// Prepends the resource domain to a root-relative resource URL; returns nil for nil or when the URL cannot be constructed.
    public static func httpURL(_ url: URL?) -> URL? {
        guard let url else {
            return nil
        }
        return URL(string: httpURLString(url.absoluteString))
    }
}
