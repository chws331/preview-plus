//
//  ThemePreset.swift
//  PreviewCore
//

import Foundation

public struct ThemePreset: Identifiable, Equatable, Sendable {
    public struct Palette: Equatable, Sendable {
        public let pageBackground: String
        public let codeBackground: String
        public let text: String
        public let accent: String

        public init(pageBackground: String, codeBackground: String, text: String, accent: String) {
            self.pageBackground = pageBackground
            self.codeBackground = codeBackground
            self.text = text
            self.accent = accent
        }
    }

    public enum Flavor: Sendable {
        case light
        case dark
        case system
    }

    public let name: String
    public let flavor: Flavor
    public let font: DocumentFontSetting
    public let boldText: Bool
    public let palette: Palette
    public let darkPalette: Palette?
    public let setting: ThemeColorsSetting

    public init(name: String, flavor: Flavor, palette: Palette, darkPalette: Palette? = nil,
                font: DocumentFontSetting = .system, boldText: Bool = false,
                usesDefaultColors: Bool = false) {
        self.name = name
        self.flavor = flavor
        self.font = font
        self.boldText = boldText
        self.palette = palette
        self.darkPalette = darkPalette
        if usesDefaultColors {
            self.setting = ThemeColorsSetting()
            return
        }
        var setting = ThemeColorsSetting()
        for scheme in ThemeColorScheme.allCases {
            let colors = scheme == .dark ? (darkPalette ?? palette) : palette
            setting.setHex(colors.pageBackground, .windowBackground, scheme)
            setting.setHex(colors.codeBackground, .codeBlockBackground, scheme)
            setting.setHex(colors.text, .textColor, scheme)
            setting.setHex(colors.accent, .linkColor, scheme)
        }
        self.setting = setting
    }

    public var id: String { name }

    public var requiredAppearance: AppearanceMode? {
        switch flavor {
        case .light: .light
        case .dark: .dark
        case .system: nil
        }
    }

    public static let appliedPresetKey = "PreviewPlus.theme.appliedPreset"

    public static var defaults: UserDefaults { PreviewPreferencesStore.storageDefaults() }

    public func recordApplied(in defaults: UserDefaults = Self.defaults) {
        defaults.set(id, forKey: Self.appliedPresetKey)
    }

    public static func applied(in defaults: UserDefaults = Self.defaults) -> ThemePreset {
        builtIn.first { $0.id == defaults.string(forKey: appliedPresetKey) } ?? defaultPreset
    }

    public struct SavedLook: Codable, Equatable, Sendable {
        public var colors: ThemeColorsSetting
        public var font: DocumentFontSetting
        public var layout: ReaderLayoutSetting
        public var appearance: AppearanceMode

        public init(
            colors: ThemeColorsSetting,
            font: DocumentFontSetting,
            layout: ReaderLayoutSetting,
            appearance: AppearanceMode
        ) {
            self.colors = colors
            self.font = font
            self.layout = layout
            self.appearance = appearance
        }
    }

    private var savedLookKey: String { "PreviewPlus.theme.savedLook.v1.\(id)" }

    public func save(_ look: SavedLook, in defaults: UserDefaults = Self.defaults) {
        guard let data = try? JSONEncoder().encode(look) else { return }
        defaults.set(data, forKey: savedLookKey)
    }

    public func restoredLook(in defaults: UserDefaults = Self.defaults) -> SavedLook {
        if let data = defaults.data(forKey: savedLookKey),
           var look = try? JSONDecoder().decode(SavedLook.self, from: data) {
            look.appearance = requiredAppearance ?? look.appearance
            return look
        }
        return SavedLook(colors: setting, font: font,
                         layout: ReaderLayoutSetting(boldText: boldText),
                         appearance: requiredAppearance ?? .automatic)
    }

    public static func clearAllSavedLooks(in defaults: UserDefaults = Self.defaults) {
        defaults.removeObject(forKey: appliedPresetKey)
        for preset in builtIn {
            defaults.removeObject(forKey: preset.savedLookKey)
        }
    }

    public static var defaultPreset: ThemePreset { builtIn[0] }

    public static let builtIn: [ThemePreset] = [
        ThemePreset(name: "Original", flavor: .system,
                    palette: Palette(pageBackground: "#FFFFFF", codeBackground: "#F5F5F7",
                                     text: "#000000", accent: "#0066CC"),
                    darkPalette: Palette(pageBackground: "#1C1C1C", codeBackground: "#2A2828",
                                         text: "#F5F5F7", accent: "#2997FF"),
                    usesDefaultColors: true),
        ThemePreset(name: "Quiet", flavor: .dark,
                    palette: Palette(pageBackground: "#4A4A4D", codeBackground: "#59595D",
                                     text: "#EBEBF4", accent: "#99B7C4")),
        ThemePreset(name: "Paper", flavor: .light,
                    palette: Palette(pageBackground: "#EEEDED", codeBackground: "#E3E1E1",
                                     text: "#262626", accent: "#DE4A4F"),
                    font: .charter),
        ThemePreset(name: "Bold", flavor: .light,
                    palette: Palette(pageBackground: "#FFFFFF", codeBackground: "#F2F2F2",
                                     text: "#1C1C1E", accent: "#007AFF"),
                    boldText: true),
        ThemePreset(name: "Calm", flavor: .light,
                    palette: Palette(pageBackground: "#FDF6E3", codeBackground: "#F6EDDB",
                                     text: "#313D45", accent: "#A0630F"),
                    font: .georgia),
        ThemePreset(name: "Focus", flavor: .light,
                    palette: Palette(pageBackground: "#FFFCF5", codeBackground: "#F5F1E4",
                                     text: "#14120B", accent: "#A0630F"),
                    font: .newYork),
        ThemePreset(name: "Graphite", flavor: .dark,
                    palette: Palette(pageBackground: "#1D1E1F", codeBackground: "#2E2F30",
                                     text: "#E0E1E0", accent: "#42A2E6")),
        ThemePreset(name: "Dusk", flavor: .dark,
                    palette: Palette(pageBackground: "#0C3742", codeBackground: "#103E49",
                                     text: "#C3CFCC", accent: "#299385")),
        ThemePreset(name: "Midnight", flavor: .dark,
                    palette: Palette(pageBackground: "#363846", codeBackground: "#313343",
                                     text: "#FFFFFF", accent: "#8BE9FD")),
    ]
}
