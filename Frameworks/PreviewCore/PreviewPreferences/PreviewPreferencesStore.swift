//
//  PreviewPreferencesStore.swift
//  PreviewCore
//

import Foundation

public enum PreviewPreferencesStore {
    public static let appGroupInfoKey = "PreviewPlusAppGroupIdentifier"

    private final class BundleToken {}

    public static var coreBundle: Bundle {
        Bundle(for: BundleToken.self)
    }

    public static func localizedCore(_ key: String, value: String = "", comment: String = "") -> String {
        coreBundle.localizedString(forKey: key, value: value.isEmpty ? key : value, table: nil)
    }

    private nonisolated(unsafe) static let cachedDefaultSharedDefaults: UserDefaults? = {
        guard let identifier = appGroupIdentifier(bundle: .main) else { return nil }
        return UserDefaults(suiteName: identifier)
    }()

    public static func appGroupIdentifier(bundle: Bundle = .main) -> String? {
        for candidate in [bundle, Bundle(for: BundleToken.self)] {
            if let identifier = candidate.object(forInfoDictionaryKey: appGroupInfoKey) as? String,
               !identifier.isEmpty,
               !identifier.hasPrefix("."),
               !identifier.contains("$(") {
                return identifier
            }
        }
        return nil
    }

    public static func sharedDefaults(bundle: Bundle = .main) -> UserDefaults? {
        if bundle === Bundle.main {
            return cachedDefaultSharedDefaults
        }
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
