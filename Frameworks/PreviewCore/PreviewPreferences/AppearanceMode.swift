//
//  AppearanceMode.swift
//  PreviewCore
//

import AppKit
import Foundation

public enum PreviewColorScheme: String, CaseIterable, Codable, Sendable {
    case light
    case dark
}

public enum AppearanceMode: String, CaseIterable, Codable, Sendable {
    case automatic
    case light
    case dark

    public static let defaultsKey = "PreviewPlus.appearance"
    public static let defaultMode: Self = .automatic

    public static var current: Self {
        get { read(from: PreviewPreferencesStore.storageDefaults()) }
        set { write(newValue, to: PreviewPreferencesStore.storageDefaults()) }
    }

    public static func read(from defaults: UserDefaults?) -> Self {
        guard let rawValue = defaults?.string(forKey: defaultsKey),
              let mode = Self(rawValue: rawValue) else { return defaultMode }
        return mode
    }

    public static func write(_ mode: Self, to defaults: UserDefaults?) {
        guard let defaults else { return }
        if mode == defaultMode {
            defaults.removeObject(forKey: defaultsKey)
        } else {
            defaults.set(mode.rawValue, forKey: defaultsKey)
        }
    }

    public var explicitColorScheme: PreviewColorScheme? {
        switch self {
        case .automatic:
            return nil
        case .light:
            return .light
        case .dark:
            return .dark
        }
    }

    public func resolvedColorScheme(systemIsDark: Bool) -> PreviewColorScheme {
        switch self {
        case .automatic:
            return systemIsDark ? .dark : .light
        case .light:
            return .light
        case .dark:
            return .dark
        }
    }

    public func resolvedColorScheme(for appearance: NSAppearance?) -> PreviewColorScheme {
        let isDark = appearance?.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        return resolvedColorScheme(systemIsDark: isDark)
    }

    public var preferredNSAppearance: NSAppearance? {
        switch self {
        case .automatic:
            return nil
        case .light:
            return NSAppearance(named: .aqua)
        case .dark:
            return NSAppearance(named: .darkAqua)
        }
    }
}
