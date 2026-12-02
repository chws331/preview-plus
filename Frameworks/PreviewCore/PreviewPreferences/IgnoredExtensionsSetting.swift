//
//  IgnoredExtensionsSetting.swift
//  PreviewCore
//

import Foundation

public enum PreviewExtensionGroup: String, CaseIterable, Codable, Hashable, Sendable {
    case archiveFolder
    case markdown
    case code
    case data

    public var title: String {
        switch self {
        case .archiveFolder: return PreviewPreferencesStore.localizedCore("Folders & Archives", comment: "Extension group")
        case .markdown: return PreviewPreferencesStore.localizedCore("Markdown", comment: "Extension group")
        case .code: return PreviewPreferencesStore.localizedCore("Source Code", comment: "Extension group")
        case .data: return PreviewPreferencesStore.localizedCore("Structured Data", comment: "Extension group")
        }
    }
}

public struct IgnoredExtensionsSetting: Equatable, Codable, Sendable {
    public static let defaultsKey = "PreviewPlus.ignoredExtensions"

    private var entries: [PreviewExtensionGroup: [String]]

    public init(entries: [PreviewExtensionGroup: [String]] = [:]) {
        var normalized: [PreviewExtensionGroup: [String]] = [:]
        for (group, list) in entries {
            let cleaned = Self.normalizedList(list)
            if !cleaned.isEmpty {
                normalized[group] = cleaned
            }
        }
        self.entries = normalized
    }

    public static func normalize(_ raw: String) -> String {
        var trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        while trimmed.hasPrefix(".") {
            trimmed.removeFirst()
        }
        return trimmed
    }

    private static func normalizedList(_ list: [String]) -> [String] {
        Array(Set(list.map(normalize).filter { !$0.isEmpty })).sorted()
    }

    public func extensions(for group: PreviewExtensionGroup) -> [String] {
        entries[group] ?? []
    }

    public mutating func setExtensions(_ list: [String], for group: PreviewExtensionGroup) {
        let cleaned = Self.normalizedList(list)
        if cleaned.isEmpty {
            entries.removeValue(forKey: group)
        } else {
            entries[group] = cleaned
        }
    }

    public mutating func add(_ raw: String, to group: PreviewExtensionGroup) {
        let ext = Self.normalize(raw)
        guard !ext.isEmpty else { return }
        var list = extensions(for: group)
        if !list.contains(ext) {
            list.append(ext)
            setExtensions(list, for: group)
        }
    }

    public mutating func remove(_ ext: String, from group: PreviewExtensionGroup) {
        let normalized = Self.normalize(ext)
        var list = extensions(for: group)
        list.removeAll { $0 == normalized }
        setExtensions(list, for: group)
    }

    public func isIgnored(extension ext: String, in group: PreviewExtensionGroup) -> Bool {
        let normalized = Self.normalize(ext)
        guard !normalized.isEmpty else { return false }
        return extensions(for: group).contains(normalized)
    }

    public func isIgnored(url: URL, in group: PreviewExtensionGroup) -> Bool {
        let ignored = extensions(for: group)
        guard !ignored.isEmpty else { return false }

        let filename = url.lastPathComponent.lowercased()
        for candidate in ignored {
            if filename.hasSuffix(".\(candidate)") {
                return true
            }
            if filename == candidate {
                return true
            }
        }

        let ext = Self.normalize(url.pathExtension)
        return !ext.isEmpty && ignored.contains(ext)
    }

    public static func guardNotIgnored(
        url: URL,
        group: PreviewExtensionGroup,
        defaults: UserDefaults? = nil
    ) throws {
        let setting = read(from: defaults ?? PreviewPreferencesStore.storageDefaults())
        if setting.isIgnored(url: url, in: group) {
            throw CocoaError(.featureUnsupported)
        }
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
        return decoded
    }

    public static func write(_ setting: Self, to defaults: UserDefaults?) {
        guard let defaults else { return }
        if setting.entries.isEmpty {
            defaults.removeObject(forKey: defaultsKey)
        } else if let data = try? JSONEncoder().encode(setting) {
            defaults.set(data, forKey: defaultsKey)
        }
    }
}
