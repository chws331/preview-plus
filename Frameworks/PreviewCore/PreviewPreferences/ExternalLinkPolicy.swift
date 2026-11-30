//
//  ExternalLinkPolicy.swift
//  PreviewCore
//

import Foundation

public enum ExternalLinkPolicy {
    public static let blockedSchemes = [
        "javascript", "vbscript", "data", "file", "about", "blob", "filesystem", "md-asset"
    ]
    public static let defaultsKey = "PreviewPlus.approvedLinkSchemes"
    public static let generationKey = defaultsKey + ".generation"

    public enum Decision: Equatable, Sendable {
        case blocked
        case open
        case confirm
    }

    public static func isExternal(_ url: URL) -> Bool {
        guard let scheme = url.scheme?.lowercased(), !scheme.isEmpty else { return false }
        return !blockedSchemes.contains(scheme)
    }

    public static func decision(for url: URL, defaults: UserDefaults?) -> Decision {
        guard isExternal(url), let scheme = url.scheme?.lowercased() else { return .blocked }
        if ["http", "https", "mailto"].contains(scheme)
            || (defaults?.bool(forKey: approvalKey(for: scheme, defaults: defaults)) ?? false) {
            return .open
        }
        return .confirm
    }

    public static func remember(_ url: URL, defaults: UserDefaults?) {
        guard isExternal(url), let scheme = url.scheme?.lowercased() else { return }
        defaults?.set(true, forKey: approvalKey(for: scheme, defaults: defaults))
    }

    public static func approvalKey(for scheme: String, defaults: UserDefaults?) -> String {
        let generation = defaults?.string(forKey: generationKey) ?? "initial"
        return defaultsKey + "." + generation + "." + scheme.lowercased()
    }

    public static func reset(defaults: UserDefaults?) {
        defaults?.set(UUID().uuidString, forKey: generationKey)
    }
}
