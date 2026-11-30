//
//  ThemeColorsSetting.swift
//  PreviewCore
//

import AppKit

public enum ThemeColorScheme: String, CaseIterable, Codable, Sendable {
    case light
    case dark
}

public enum ThemeColorSlot: String, CaseIterable, Codable, Sendable {
    case windowBackground
    case codeBlockBackground
    case textColor
    case linkColor
}

public struct PreviewThemeOverrides: Equatable, Sendable {
    public var lightCodeBackground: String?
    public var darkCodeBackground: String?
    public var lightPageBackground: String?
    public var darkPageBackground: String?
    public var lightText: String?
    public var darkText: String?
    public var lightLink: String?
    public var darkLink: String?

    public init(
        lightCodeBackground: String? = nil,
        darkCodeBackground: String? = nil,
        lightPageBackground: String? = nil,
        darkPageBackground: String? = nil,
        lightText: String? = nil,
        darkText: String? = nil,
        lightLink: String? = nil,
        darkLink: String? = nil
    ) {
        self.lightCodeBackground = lightCodeBackground
        self.darkCodeBackground = darkCodeBackground
        self.lightPageBackground = lightPageBackground
        self.darkPageBackground = darkPageBackground
        self.lightText = lightText
        self.darkText = darkText
        self.lightLink = lightLink
        self.darkLink = darkLink
    }

    public static func sanitizedHexColor(_ value: String?) -> String? {
        guard let value,
              value.range(
                  of: "^#[0-9a-fA-F]{6}([0-9a-fA-F]{2})?$",
                  options: .regularExpression
              ) != nil else { return nil }
        return value
    }

    public var css: String {
        var rules: [String] = []
        if let light = Self.sanitizedHexColor(lightCodeBackground) {
            rules.append(":root { --code-bg: \(light); }")
        }
        if let dark = Self.sanitizedHexColor(darkCodeBackground) {
            rules.append(":root[data-mdp-color-scheme=\"dark\"] { --code-bg: \(dark); }")
            rules.append("""
            @media (prefers-color-scheme: dark) {
                :root:not([data-mdp-color-scheme="light"]) { --code-bg: \(dark); }
            }
            """)
        }
        if let light = Self.sanitizedHexColor(lightText) {
            rules.append(":root { --text: \(light); }")
        }
        if let dark = Self.sanitizedHexColor(darkText) {
            rules.append(":root[data-mdp-color-scheme=\"dark\"] { --text: \(dark); }")
            rules.append("""
            @media (prefers-color-scheme: dark) {
                :root:not([data-mdp-color-scheme="light"]) { --text: \(dark); }
            }
            """)
        }
        if let light = Self.sanitizedHexColor(lightLink) {
            rules.append(":root { --link: \(light); }")
        }
        if let dark = Self.sanitizedHexColor(darkLink) {
            rules.append(":root[data-mdp-color-scheme=\"dark\"] { --link: \(dark); }")
            rules.append("""
            @media (prefers-color-scheme: dark) {
                :root:not([data-mdp-color-scheme="light"]) { --link: \(dark); }
            }
            """)
        }
        if let light = Self.sanitizedHexColor(lightPageBackground) {
            rules.append("html { background: \(light); --mdp-page-bg: \(light); }")
        }
        if let dark = Self.sanitizedHexColor(darkPageBackground) {
            rules.append(":root[data-mdp-color-scheme=\"dark\"] { background: \(dark); --mdp-page-bg: \(dark); }")
            rules.append("""
            @media (prefers-color-scheme: dark) {
                html:not([data-mdp-color-scheme="light"]) { background: \(dark); --mdp-page-bg: \(dark); }
            }
            """)
        }
        guard !rules.isEmpty else { return "" }
        return "@media screen {\n" + rules.joined(separator: "\n") + "\n}"
    }
}

public struct ResolvedThemePalette: @unchecked Sendable {
    public let colorScheme: PreviewColorScheme
    public let background: NSColor
    public let codeBackground: NSColor
    public let text: NSColor
    public let link: NSColor
    public let secondaryText: NSColor
    public let separator: NSColor

    public init(
        colorScheme: PreviewColorScheme,
        background: NSColor,
        codeBackground: NSColor,
        text: NSColor,
        link: NSColor,
        secondaryText: NSColor,
        separator: NSColor
    ) {
        self.colorScheme = colorScheme
        self.background = background
        self.codeBackground = codeBackground
        self.text = text
        self.link = link
        self.secondaryText = secondaryText
        self.separator = separator
    }
}

public struct ThemeColorsSetting: Equatable, Codable, Sendable {
    private var values: [ThemeColorScheme: [ThemeColorSlot: String]] = [:]

    public init() {}

    public static func defaultsKey(_ scheme: ThemeColorScheme, _ slot: ThemeColorSlot) -> String {
        "PreviewPlus.themeColor.\(scheme.rawValue).\(slot.rawValue)"
    }

    private static var defaults: UserDefaults? {
        PreviewPreferencesStore.sharedDefaults() ?? .standard
    }

    public static var current: Self {
        get { read(from: defaults) }
        set { write(newValue, to: defaults) }
    }

    public static func read(from defaults: UserDefaults?) -> Self {
        var setting = Self()
        guard let defaults else { return setting }
        for scheme in ThemeColorScheme.allCases {
            for slot in ThemeColorSlot.allCases {
                guard let raw = defaults.string(forKey: defaultsKey(scheme, slot)),
                      let hex = PreviewThemeOverrides.sanitizedHexColor(raw) else { continue }
                setting.values[scheme, default: [:]][slot] = hex
            }
        }
        return setting
    }

    public static func write(_ setting: Self, to defaults: UserDefaults?) {
        guard let defaults else { return }
        for scheme in ThemeColorScheme.allCases {
            for slot in ThemeColorSlot.allCases {
                let key = defaultsKey(scheme, slot)
                if let hex = setting.hexValue(slot, scheme) {
                    defaults.set(hex, forKey: key)
                } else {
                    defaults.removeObject(forKey: key)
                }
            }
        }
    }

    public var isCustomized: Bool {
        values.values.contains { !$0.isEmpty }
    }

    public var hasWindowBackgroundOverride: Bool {
        hexValue(.windowBackground, .light) != nil
            || hexValue(.windowBackground, .dark) != nil
    }

    public func hasWindowBackgroundOverride(for scheme: ThemeColorScheme) -> Bool {
        hexValue(.windowBackground, scheme) != nil
    }

    public func hexValue(_ slot: ThemeColorSlot, _ scheme: ThemeColorScheme) -> String? {
        values[scheme]?[slot]
    }

    public func color(_ slot: ThemeColorSlot, _ scheme: ThemeColorScheme) -> NSColor? {
        hexValue(slot, scheme).flatMap(Self.color(fromHex:))
    }

    public mutating func setHex(_ hex: String?,
                                _ slot: ThemeColorSlot,
                                _ scheme: ThemeColorScheme) {
        guard let sanitized = PreviewThemeOverrides.sanitizedHexColor(hex) else {
            values[scheme]?[slot] = nil
            return
        }
        values[scheme, default: [:]][slot] = sanitized
    }

    public mutating func setColor(_ color: NSColor,
                                  _ slot: ThemeColorSlot,
                                  _ scheme: ThemeColorScheme) {
        guard let hex = Self.hexString(from: color) else { return }
        if hex == Self.hexString(from: Self.defaultColor(slot, scheme)) {
            values[scheme]?[slot] = nil
        } else {
            values[scheme, default: [:]][slot] = hex
        }
    }

    public static func defaultColor(_ slot: ThemeColorSlot, _ scheme: ThemeColorScheme) -> NSColor {
        switch (slot, scheme) {
        case (.windowBackground, .light):
            return .white
        case (.windowBackground, .dark):
            return NSColor(srgbRed: 28 / 255, green: 28 / 255, blue: 28 / 255, alpha: 1)
        case (.codeBlockBackground, .light):
            return NSColor(srgbRed: 245 / 255, green: 245 / 255, blue: 247 / 255, alpha: 1)
        case (.codeBlockBackground, .dark):
            return NSColor(srgbRed: 42 / 255, green: 40 / 255, blue: 40 / 255, alpha: 1)
        case (.textColor, .light):
            return NSColor(srgbRed: 0, green: 0, blue: 0, alpha: 1)
        case (.textColor, .dark):
            return NSColor(srgbRed: 245 / 255, green: 245 / 255, blue: 247 / 255, alpha: 1)
        case (.linkColor, .light):
            return NSColor(srgbRed: 0, green: 102 / 255, blue: 204 / 255, alpha: 1)
        case (.linkColor, .dark):
            return NSColor(srgbRed: 41 / 255, green: 151 / 255, blue: 255 / 255, alpha: 1)
        }
    }

    public func resolvedPalette(for scheme: PreviewColorScheme) -> ResolvedThemePalette {
        let themeScheme: ThemeColorScheme = scheme == .dark ? .dark : .light
        let bg = color(.windowBackground, themeScheme) ?? Self.defaultColor(.windowBackground, themeScheme)
        let codeBg = color(.codeBlockBackground, themeScheme) ?? Self.defaultColor(.codeBlockBackground, themeScheme)
        let text = color(.textColor, themeScheme) ?? Self.defaultColor(.textColor, themeScheme)
        let link = color(.linkColor, themeScheme) ?? Self.defaultColor(.linkColor, themeScheme)
        let secondary = text.withAlphaComponent(0.55)
        let separator = text.withAlphaComponent(scheme == .dark ? 0.14 : 0.1)
        return ResolvedThemePalette(
            colorScheme: scheme,
            background: bg,
            codeBackground: codeBg,
            text: text,
            link: link,
            secondaryText: secondary,
            separator: separator
        )
    }

    public var markdownThemeOverrides: PreviewThemeOverrides? {
        let lightCode = hexValue(.codeBlockBackground, .light)
        let darkCode = hexValue(.codeBlockBackground, .dark)
        let lightPage = hexValue(.windowBackground, .light)
        let darkPage = hexValue(.windowBackground, .dark)
        let lightText = hexValue(.textColor, .light)
        let darkText = hexValue(.textColor, .dark)
        let lightLink = hexValue(.linkColor, .light)
        let darkLink = hexValue(.linkColor, .dark)
        guard lightCode != nil || darkCode != nil
                || lightPage != nil || darkPage != nil
                || lightText != nil || darkText != nil
                || lightLink != nil || darkLink != nil else { return nil }
        return PreviewThemeOverrides(
            lightCodeBackground: lightCode,
            darkCodeBackground: darkCode,
            lightPageBackground: lightPage,
            darkPageBackground: darkPage,
            lightText: lightText,
            darkText: darkText,
            lightLink: lightLink,
            darkLink: darkLink
        )
    }

    public static func hexString(from color: NSColor) -> String? {
        guard let srgb = color.usingColorSpace(.sRGB) else { return nil }
        let red = Int((srgb.redComponent * 255).rounded())
        let green = Int((srgb.greenComponent * 255).rounded())
        let blue = Int((srgb.blueComponent * 255).rounded())
        return String(format: "#%02X%02X%02X", red, green, blue)
    }

    public static func color(fromHex hex: String) -> NSColor? {
        guard let sanitized = PreviewThemeOverrides.sanitizedHexColor(hex) else { return nil }
        let digits = String(sanitized.dropFirst())
        var value: UInt64 = 0
        guard Scanner(string: digits).scanHexInt64(&value) else { return nil }
        let alpha: CGFloat
        if digits.count == 8 {
            alpha = CGFloat(value & 0xFF) / 255
            value >>= 8
        } else {
            alpha = 1
        }
        return NSColor(
            srgbRed: CGFloat((value >> 16) & 0xFF) / 255,
            green: CGFloat((value >> 8) & 0xFF) / 255,
            blue: CGFloat(value & 0xFF) / 255,
            alpha: alpha
        )
    }
}
