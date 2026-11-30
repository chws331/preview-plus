//
//  DataPreviewSettings.swift
//  PreviewCore
//

import Foundation

public struct DataPreviewSettings: Equatable, Codable, Sendable {
    public static let defaultsKey = "PreviewPlus.dataPreviewSettings"

    public var csvFirstRowIsHeader: Bool
    public var jsonDefaultExpandDepth: Int

    public init(
        csvFirstRowIsHeader: Bool = true,
        jsonDefaultExpandDepth: Int = 2
    ) {
        self.csvFirstRowIsHeader = csvFirstRowIsHeader
        self.jsonDefaultExpandDepth = min(max(jsonDefaultExpandDepth, 0), 6)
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
            csvFirstRowIsHeader: decoded.csvFirstRowIsHeader,
            jsonDefaultExpandDepth: decoded.jsonDefaultExpandDepth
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
