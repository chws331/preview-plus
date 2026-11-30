//
//  PreviewPreferencesStore.swift
//  PreviewCore
//

import Foundation

public enum PreviewPreferencesStore {
    public static let appGroupInfoKey = "PreviewPlusAppGroupIdentifier"

    private final class BundleToken {}

    public static func appGroupIdentifier(bundle: Bundle = .main) -> String? {
        for candidate in [bundle, Bundle(for: BundleToken.self)] {
            if let identifier = candidate.object(forInfoDictionaryKey: appGroupInfoKey) as? String,
               !identifier.isEmpty,
               !identifier.contains("$(") {
                return identifier
            }
        }
        return nil
    }

    public static func sharedDefaults(bundle: Bundle = .main) -> UserDefaults? {
        guard let identifier = appGroupIdentifier(bundle: bundle) else { return nil }
        return UserDefaults(suiteName: identifier)
    }

    public static func storageDefaults(bundle: Bundle = .main) -> UserDefaults {
        sharedDefaults(bundle: bundle) ?? .standard
    }

    public static func appGroupContainerURL(bundle: Bundle = .main) -> URL? {
        guard let identifier = appGroupIdentifier(bundle: bundle) else { return nil }
        return FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: identifier)
    }
}
