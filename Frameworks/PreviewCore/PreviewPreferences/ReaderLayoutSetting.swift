//
//  ReaderLayoutSetting.swift
//  PreviewCore
//

import Foundation

public struct ReaderLayoutSetting: Equatable, Codable, Sendable {
    public var boldText = false
    public var isCustomized = false
    public var lineSpacing = defaultLineSpacing
    public var characterSpacingPercent = 0.0
    public var wordSpacingPercent = 0.0
    public var marginsPercent = 0.0

    public static let defaultLineSpacing = Double(PreviewTypography.bodyLineHeight)
    public static let lineSpacingRange = 1.0...2.0
    public static let characterSpacingRange = -5.0...12.0
    public static let wordSpacingRange = -10.0...25.0
    public static let marginsRange = -100.0...100.0

    public init(
        boldText: Bool = false,
        isCustomized: Bool = false,
        lineSpacing: Double = defaultLineSpacing,
        characterSpacingPercent: Double = 0.0,
        wordSpacingPercent: Double = 0.0,
        marginsPercent: Double = 0.0
    ) {
        self.boldText = boldText
        self.isCustomized = isCustomized
        self.lineSpacing = Self.clamp(lineSpacing, to: Self.lineSpacingRange)
        self.characterSpacingPercent = Self.clamp(characterSpacingPercent, to: Self.characterSpacingRange)
        self.wordSpacingPercent = Self.clamp(wordSpacingPercent, to: Self.wordSpacingRange)
        self.marginsPercent = Self.clamp(marginsPercent, to: Self.marginsRange)
    }

    public var effective: Self {
        isCustomized ? self : Self(boldText: boldText)
    }

    public var pageInset: Int {
        Int(0.9 * max(0, effective.marginsPercent))
    }

    public var cssVariables: String {
        let applied = effective
        var lines: [String] = []
        if applied.boldText {
            lines.append("--mdp-body-weight: 600;")
        }
        if applied.lineSpacing != Self.defaultLineSpacing {
            lines.append("--mdp-line-height: \(Self.format(applied.lineSpacing));")
        }
        if applied.characterSpacingPercent != 0 {
            lines.append("--mdp-letter-spacing: \(Self.format(applied.characterSpacingPercent / 100))em;")
        }
        if applied.wordSpacingPercent != 0 {
            lines.append("--mdp-word-spacing: \(Self.format(applied.wordSpacingPercent / 100))em;")
        }
        if applied.marginsPercent != 0 {
            lines.append("--mdp-page-inset: \(pageInset)px;")
            let padding = PreviewTypography.pagePaddingHorizontal * (1 + min(0, applied.marginsPercent) / 100)
            lines.append("--mdp-page-padding: \(Int(padding))px;")
        }
        return lines.joined(separator: "\n    ")
    }

    public var pageCSS: String {
        let variables = cssVariables
        guard !variables.isEmpty else { return "" }
        return ":root {\n    \(variables)\n}"
    }

    private static func format(_ value: Double) -> String {
        String(format: "%.3f", locale: Locale(identifier: "en_US_POSIX"), value)
    }

    private enum Key {
        static let boldText = "PreviewPlus.readerLayout.boldText"
        static let isCustomized = "PreviewPlus.readerLayout.customized"
        static let lineSpacing = "PreviewPlus.readerLayout.lineSpacing"
        static let characterSpacing = "PreviewPlus.readerLayout.characterSpacing"
        static let wordSpacing = "PreviewPlus.readerLayout.wordSpacing"
        static let margins = "PreviewPlus.readerLayout.margins"
    }

    public static var current: Self {
        get { read(from: PreviewPreferencesStore.storageDefaults()) }
        set { write(newValue, to: PreviewPreferencesStore.storageDefaults()) }
    }

    private static var numericFields: [(key: String,
                                       path: WritableKeyPath<Self, Double>,
                                       defaultValue: Double,
                                       range: ClosedRange<Double>)] {
        [
            (Key.lineSpacing, \.lineSpacing, defaultLineSpacing, lineSpacingRange),
            (Key.characterSpacing, \.characterSpacingPercent, 0, characterSpacingRange),
            (Key.wordSpacing, \.wordSpacingPercent, 0, wordSpacingRange),
            (Key.margins, \.marginsPercent, 0, marginsRange)
        ]
    }

    public static func read(from defaults: UserDefaults?) -> Self {
        guard let defaults else { return Self() }
        var setting = Self()
        setting.boldText = defaults.bool(forKey: Key.boldText)
        setting.isCustomized = defaults.bool(forKey: Key.isCustomized)
        for field in numericFields {
            guard let stored = defaults.object(forKey: field.key) as? NSNumber else { continue }
            setting[keyPath: field.path] = clamp(stored.doubleValue, to: field.range)
        }
        return setting
    }

    public static func write(_ setting: Self, to defaults: UserDefaults?) {
        guard let defaults else { return }
        store(setting.boldText ? true : nil, forKey: Key.boldText, in: defaults)
        store(setting.isCustomized ? true : nil, forKey: Key.isCustomized, in: defaults)
        for field in numericFields {
            let value = setting[keyPath: field.path]
            store(value == field.defaultValue ? nil : value, forKey: field.key, in: defaults)
        }
    }

    private static func store(_ value: Any?, forKey key: String, in defaults: UserDefaults) {
        if let value {
            defaults.set(value, forKey: key)
        } else {
            defaults.removeObject(forKey: key)
        }
    }

    private static func clamp(_ value: Double, to range: ClosedRange<Double>) -> Double {
        min(max(value, range.lowerBound), range.upperBound)
    }
}
