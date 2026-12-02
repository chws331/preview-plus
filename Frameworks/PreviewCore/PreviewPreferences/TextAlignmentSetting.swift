//
//  TextAlignmentSetting.swift
//  PreviewCore
//

import Foundation

public enum TextAlignmentSetting: String, CaseIterable, Codable, Sendable {
    case automatic, left, center, right, justified

    public static let defaultsKey = "PreviewPlus.textAlignment"

    public static var current: Self {
        get { read(from: PreviewPreferencesStore.storageDefaults()) }
        set { write(newValue, to: PreviewPreferencesStore.storageDefaults()) }
    }

    public static func read(from defaults: UserDefaults?) -> Self {
        defaults?.string(forKey: defaultsKey).flatMap(Self.init(rawValue:)) ?? .automatic
    }

    public static func write(_ value: Self, to defaults: UserDefaults?) {
        if value == .automatic {
            defaults?.removeObject(forKey: defaultsKey)
        } else {
            defaults?.set(value.rawValue, forKey: defaultsKey)
        }
    }

    public var title: String {
        switch self {
        case .automatic: PreviewPreferencesStore.localizedCore("Automatic", comment: "Text alignment")
        case .left: PreviewPreferencesStore.localizedCore("Left", comment: "Text alignment")
        case .center: PreviewPreferencesStore.localizedCore("Center", comment: "Text alignment")
        case .right: PreviewPreferencesStore.localizedCore("Right", comment: "Text alignment")
        case .justified: PreviewPreferencesStore.localizedCore("Justified", comment: "Text alignment")
        }
    }

    public var styleBlock: String {
        guard self != .automatic else { return "" }
        let alignment = self == .justified ? "justify" : rawValue
        return """
        <style>
        article.markdown-body :is(p, li, dt, dd, h1, h2, h3, h4, h5, h6):not(
            center *, [align], [align] *, [style*="text-align" i], [style*="text-align" i] *,
            table *, pre *, .mermaid *, .katex *
        ) {
            text-align: \(alignment);
            text-align-last: auto;
        }
        article.markdown-body :is(pre, .md-code-wrap):not(center *, [align], [align] *, [style*="text-align" i], [style*="text-align" i] *) {
            text-align: start;
            text-align-last: auto;
        }
        </style>
        """
    }
}
