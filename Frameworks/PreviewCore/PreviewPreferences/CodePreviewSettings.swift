//
//  CodePreviewSettings.swift
//  PreviewCore
//

import Foundation

public struct CodePreviewSettings: Equatable, Codable, Sendable {
    public static let defaultsKey = "PreviewPlus.codePreviewSettings"

    public var showsLineNumbers: Bool
    public var wrapsLines: Bool
    public var fontSize: Double
    public var tabWidth: Int

    public init(
        showsLineNumbers: Bool = true,
        wrapsLines: Bool = false,
        fontSize: Double = 13,
        tabWidth: Int = 4
    ) {
        self.showsLineNumbers = showsLineNumbers
        self.wrapsLines = wrapsLines
        self.fontSize = min(max(fontSize, 10), 24)
        self.tabWidth = min(max(tabWidth, 2), 8)
    }

    public static var current: Self {
        get { read(from: PreviewPreferencesStore.storageDefaults()) }
        set { write(newValue, to: PreviewPreferencesStore.storageDefaults()) }
    }

    public static func read(from defaults: UserDefaults?) -> Self {
        guard let data = defaults?.data(forKey: defaultsKey),
              let decoded = try? JSONDecoder().decode(Self.self, from: data) else {
            return Self()
        }
        return Self(
            showsLineNumbers: decoded.showsLineNumbers,
            wrapsLines: decoded.wrapsLines,
            fontSize: decoded.fontSize,
            tabWidth: decoded.tabWidth
        )
    }

    public static func write(_ settings: Self, to defaults: UserDefaults?) {
        guard let defaults else { return }
        if settings == Self() {
            defaults.removeObject(forKey: defaultsKey)
        } else if let data = try? JSONEncoder().encode(settings) {
            defaults.set(data, forKey: defaultsKey)
        }
    }
}
