//
//  FolderPreviewSettings.swift
//  PreviewCore
//

import CoreGraphics
import Foundation

public enum FolderPreviewColumn: String, CaseIterable, Codable, Hashable, Sendable {
    case size
    case dateModified
    case kind
    case dimensions

    public var defaultWidth: CGFloat {
        switch self {
        case .size: return 92
        case .dateModified: return 148
        case .kind: return 130
        case .dimensions: return 110
        }
    }

    public var minWidth: CGFloat {
        switch self {
        case .size: return 70
        case .dateModified: return 110
        case .kind: return 90
        case .dimensions: return 84
        }
    }
}

public enum FolderPreviewSortField: String, CaseIterable, Codable, Hashable, Sendable {
    case name
    case size
    case dateModified
    case kind
    case dimensions
}

public struct FolderPreviewSettings: Equatable, Codable, Sendable {
    public static let defaultsKey = "PreviewPlus.folderPreviewSettings"
    public static let defaultVisibleColumns: Set<FolderPreviewColumn> = [.size, .dateModified]

    public var visibleColumns: Set<FolderPreviewColumn>
    public var showsHiddenFiles: Bool
    public var showsThumbnails: Bool
    public var calculatesFolderSizes: Bool
    public var sortField: FolderPreviewSortField
    public var sortAscending: Bool

    public init(
        visibleColumns: Set<FolderPreviewColumn> = Self.defaultVisibleColumns,
        showsHiddenFiles: Bool = false,
        showsThumbnails: Bool = true,
        calculatesFolderSizes: Bool = true,
        sortField: FolderPreviewSortField = .name,
        sortAscending: Bool = true
    ) {
        self.visibleColumns = visibleColumns
        self.showsHiddenFiles = showsHiddenFiles
        self.showsThumbnails = showsThumbnails
        self.calculatesFolderSizes = calculatesFolderSizes
        self.sortField = sortField
        self.sortAscending = sortAscending
    }

    public func isColumnVisible(_ column: FolderPreviewColumn) -> Bool {
        visibleColumns.contains(column)
    }

    public mutating func setColumn(_ column: FolderPreviewColumn, visible: Bool) {
        if visible {
            visibleColumns.insert(column)
        } else {
            visibleColumns.remove(column)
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

    public static func write(_ settings: Self, to defaults: UserDefaults?) {
        guard let defaults else { return }
        if settings == Self() {
            defaults.removeObject(forKey: defaultsKey)
        } else if let data = try? JSONEncoder().encode(settings) {
            defaults.set(data, forKey: defaultsKey)
        }
    }
}
