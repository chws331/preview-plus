//
//  PreviewLimitsSetting.swift
//  PreviewCore
//

import Foundation

public struct PreviewLimitsSetting: Equatable, Codable, Sendable {
    public static let defaultsKey = "PreviewPlus.limits"

    public static let textBytePresets: [Int] = [
        256 * 1024,
        512 * 1024,
        1024 * 1024,
        2 * 1024 * 1024,
        4 * 1024 * 1024,
    ]

    public var maxTextPreviewBytes: Int
    public var maxDataTableRows: Int
    public var maxSQLitePreviewRows: Int

    public init(
        maxTextPreviewBytes: Int = 512 * 1024,
        maxDataTableRows: Int = 1_000,
        maxSQLitePreviewRows: Int = 500
    ) {
        self.maxTextPreviewBytes = min(max(maxTextPreviewBytes, 64 * 1024), 8 * 1024 * 1024)
        self.maxDataTableRows = min(max(maxDataTableRows, 100), 10_000)
        self.maxSQLitePreviewRows = min(max(maxSQLitePreviewRows, 50), 5_000)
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
            maxTextPreviewBytes: decoded.maxTextPreviewBytes,
            maxDataTableRows: decoded.maxDataTableRows,
            maxSQLitePreviewRows: decoded.maxSQLitePreviewRows
        )
    }

    public static func write(_ setting: Self, to defaults: UserDefaults?) {
        guard let defaults else { return }
        if setting == Self() {
            defaults.removeObject(forKey: defaultsKey)
        } else if let data = try? JSONEncoder().encode(setting) {
            defaults.set(data, forKey: defaultsKey)
        }
    }
}
