//
//  DocumentFontSetting.swift
//  PreviewCore
//

import CoreGraphics
import Foundation

public enum PreviewTypography {
    public static let preferredPageWidth: CGFloat = 900
    public static let contentColumnWidth = Int(preferredPageWidth) - 80
    public static let pagePaddingHorizontal: CGFloat = 40
    public static let bodyFontFamily = "-apple-system, BlinkMacSystemFont, \"SF Pro Text\", system-ui, sans-serif"
    public static let codeFontFamily = "ui-monospace, \"SF Mono\", Menlo, monospace"
    public static let bodyFontSize: CGFloat = 15
    public static let bodyLineHeight: CGFloat = 1.6
    public static let themeStyleElementID = "mdp-theme-overrides"
    public static let readerLayoutStyleElementID = "mdp-reader-layout"
}

public enum DocumentFontSetting: String, CaseIterable, Codable, Sendable {
    case system
    case athelas
    case avenirNext
    case charter
    case georgia
    case iowan
    case newYork
    case palatino
    case rounded
    case seravek
    case timesNewRoman
    case monospace

    public static let defaultsKey = "PreviewPlus.documentFont"
    public static let defaultSetting: Self = .system

    public var fontFamily: String {
        switch self {
        case .system: return PreviewTypography.bodyFontFamily
        case .athelas: return "Athelas, ui-serif, Georgia, serif"
        case .avenirNext: return "\"Avenir Next\", Avenir, -apple-system, system-ui, sans-serif"
        case .charter: return "Charter, ui-serif, Georgia, serif"
        case .georgia: return "Georgia, ui-serif, serif"
        case .iowan: return "\"Iowan Old Style\", ui-serif, Georgia, serif"
        case .newYork: return "ui-serif, \"New York\", \"Iowan Old Style\", Georgia, serif"
        case .palatino: return "Palatino, \"Palatino Linotype\", ui-serif, Georgia, serif"
        case .rounded: return "ui-rounded, \"SF Pro Rounded\", -apple-system, system-ui, sans-serif"
        case .seravek: return "Seravek, -apple-system, system-ui, sans-serif"
        case .timesNewRoman: return "\"Times New Roman\", Times, serif"
        case .monospace: return PreviewTypography.codeFontFamily
        }
    }

    public var isSerif: Bool {
        switch self {
        case .athelas, .charter, .georgia, .iowan, .newYork, .palatino, .timesNewRoman:
            return true
        case .system, .avenirNext, .rounded, .seravek, .monospace:
            return false
        }
    }

    public var codeFontSize: String {
        switch self {
        case .monospace: return "1em"
        default: return isSerif ? "0.86em" : "0.9em"
        }
    }

    public var title: String {
        switch self {
        case .system: return PreviewPreferencesStore.localizedCore("Original", comment: "Document font")
        case .athelas: return PreviewPreferencesStore.localizedCore("Athelas", comment: "Document font")
        case .avenirNext: return PreviewPreferencesStore.localizedCore("Avenir Next", comment: "Document font")
        case .charter: return PreviewPreferencesStore.localizedCore("Charter", comment: "Document font")
        case .georgia: return PreviewPreferencesStore.localizedCore("Georgia", comment: "Document font")
        case .iowan: return PreviewPreferencesStore.localizedCore("Iowan", comment: "Document font")
        case .newYork: return PreviewPreferencesStore.localizedCore("New York", comment: "Document font")
        case .palatino: return PreviewPreferencesStore.localizedCore("Palatino", comment: "Document font")
        case .rounded: return PreviewPreferencesStore.localizedCore("SF Rounded", comment: "Document font")
        case .seravek: return PreviewPreferencesStore.localizedCore("Seravek", comment: "Document font")
        case .timesNewRoman: return PreviewPreferencesStore.localizedCore("Times New Roman", comment: "Document font")
        case .monospace: return PreviewPreferencesStore.localizedCore("Monospace", comment: "Document font")
        }
    }

    public static var current: Self {
        get { read(from: PreviewPreferencesStore.storageDefaults()) }
        set { write(newValue, to: PreviewPreferencesStore.storageDefaults()) }
    }

    public static func read(from defaults: UserDefaults?) -> Self {
        guard let raw = defaults?.string(forKey: defaultsKey),
              let setting = Self(rawValue: raw) else { return defaultSetting }
        return setting
    }

    public static func write(_ setting: Self, to defaults: UserDefaults?) {
        if setting == defaultSetting {
            defaults?.removeObject(forKey: defaultsKey)
        } else {
            defaults?.set(setting.rawValue, forKey: defaultsKey)
        }
    }
}
