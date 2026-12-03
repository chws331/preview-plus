//
//  PreviewNode.swift
//  PreviewCore
//

import Foundation
import UniformTypeIdentifiers

public struct PixelDimensions: Equatable, Hashable, Sendable {
    public let width: Int
    public let height: Int

    public init(width: Int, height: Int) {
        self.width = width
        self.height = height
    }

    public var formatted: String {
        "\(width) × \(height)"
    }

    public var area: Int64 {
        Int64(width) * Int64(height)
    }
}

public struct ArchiveRawEntry: Equatable, Sendable {
    public let path: String
    public let isDirectory: Bool
    public let uncompressedSize: Int64?
    public let modifiedDate: Date?
    public let isEncrypted: Bool

    public init(
        path: String,
        isDirectory: Bool,
        uncompressedSize: Int64? = nil,
        modifiedDate: Date? = nil,
        isEncrypted: Bool = false
    ) {
        self.path = path
        self.isDirectory = isDirectory
        self.uncompressedSize = uncompressedSize
        self.modifiedDate = modifiedDate
        self.isEncrypted = isEncrypted
    }
}

public final class PreviewNode {
    public let name: String
    public let relativePath: String
    public let fileURL: URL?
    public let isDirectory: Bool
    public let isPackage: Bool
    public let isHidden: Bool
    public let isEncrypted: Bool
    public var byteSize: Int64?
    public var modifiedDate: Date?
    public let contentType: UTType?
    public let kindDescription: String
    public var pixelDimensions: PixelDimensions?
    public var children: [PreviewNode]?

    public var isExpandableFolder: Bool {
        isDirectory && !isPackage
    }

    public init(
        name: String,
        relativePath: String,
        fileURL: URL? = nil,
        isDirectory: Bool,
        isPackage: Bool = false,
        isHidden: Bool = false,
        isEncrypted: Bool = false,
        byteSize: Int64? = nil,
        modifiedDate: Date? = nil,
        contentType: UTType? = nil,
        kindDescription: String? = nil,
        pixelDimensions: PixelDimensions? = nil,
        children: [PreviewNode]? = nil
    ) {
        self.name = name
        self.relativePath = relativePath
        self.fileURL = fileURL
        self.isDirectory = isDirectory
        self.isPackage = isPackage
        self.isHidden = isHidden
        self.isEncrypted = isEncrypted
        self.byteSize = byteSize
        self.modifiedDate = modifiedDate
        let resolvedType = contentType ?? Self.inferredContentType(
            name: name,
            isDirectory: isDirectory && !isPackage
        )
        self.contentType = resolvedType
        self.kindDescription = kindDescription ?? Self.resolvedKindDescription(
            for: resolvedType,
            name: name,
            isDirectory: isDirectory && !isPackage
        )
        self.pixelDimensions = pixelDimensions
        self.children = children
    }

    public static func inferredContentType(name: String, isDirectory: Bool) -> UTType {
        if isDirectory {
            return .folder
        }
        let ext = (name as NSString).pathExtension
        if !ext.isEmpty, let type = UTType(filenameExtension: ext) {
            return type
        }
        return .data
    }

    public static func resolvedKindDescription(
        for contentType: UTType?,
        name: String,
        isDirectory: Bool
    ) -> String {
        if isDirectory {
            return UTType.folder.localizedDescription
                ?? PreviewPreferencesStore.localizedCore("Folder", comment: "Folder kind fallback")
        }
        if let desc = contentType?.localizedDescription, !desc.isEmpty {
            return desc
        }
        let ext = (name as NSString).pathExtension.uppercased()
        if !ext.isEmpty {
            return String(
                format: PreviewPreferencesStore.localizedCore("%@ File", comment: "Fallback file kind with extension"),
                ext
            )
        }
        return PreviewPreferencesStore.localizedCore("Document", comment: "Generic document kind")
    }

    public static func isHiddenFilename(_ name: String) -> Bool {
        name.hasPrefix(".") || name == "__MACOSX"
    }

    public static func sorted(
        _ nodes: [PreviewNode],
        by field: FolderPreviewSortField,
        ascending: Bool
    ) -> [PreviewNode] {
        nodes.sorted { lhs, rhs in
            if lhs.isExpandableFolder != rhs.isExpandableFolder {
                return lhs.isExpandableFolder
            }

            switch field {
            case .name:
                let cmp = lhs.name.localizedStandardCompare(rhs.name)
                if cmp == .orderedSame { return false }
                return ascending ? (cmp == .orderedAscending) : (cmp == .orderedDescending)

            case .size:
                if let lSize = lhs.byteSize, let rSize = rhs.byteSize, lSize != rSize {
                    return ascending ? (lSize < rSize) : (lSize > rSize)
                }
                if (lhs.byteSize != nil) != (rhs.byteSize != nil) {
                    return lhs.byteSize != nil
                }
                return lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending

            case .dateModified:
                if let lDate = lhs.modifiedDate, let rDate = rhs.modifiedDate, lDate != rDate {
                    return ascending ? (lDate < rDate) : (lDate > rDate)
                }
                if (lhs.modifiedDate != nil) != (rhs.modifiedDate != nil) {
                    return lhs.modifiedDate != nil
                }
                return lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending

            case .kind:
                let cmp = lhs.kindDescription.localizedStandardCompare(rhs.kindDescription)
                if cmp != .orderedSame {
                    return ascending ? (cmp == .orderedAscending) : (cmp == .orderedDescending)
                }
                return lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending

            case .dimensions:
                if let lDim = lhs.pixelDimensions, let rDim = rhs.pixelDimensions, lDim.area != rDim.area {
                    return ascending ? (lDim.area < rDim.area) : (lDim.area > rDim.area)
                }
                if (lhs.pixelDimensions != nil) != (rhs.pixelDimensions != nil) {
                    return lhs.pixelDimensions != nil
                }
                return lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending
            }
        }
    }
}

public struct ArchiveTreeSummary: Equatable, Sendable {
    public let fileCount: Int
    public let folderCount: Int
    public let totalUncompressedBytes: Int64
    public let hasEncryptedEntries: Bool
    public let isTruncated: Bool

    public init(
        fileCount: Int,
        folderCount: Int,
        totalUncompressedBytes: Int64,
        hasEncryptedEntries: Bool,
        isTruncated: Bool
    ) {
        self.fileCount = fileCount
        self.folderCount = folderCount
        self.totalUncompressedBytes = totalUncompressedBytes
        self.hasEncryptedEntries = hasEncryptedEntries
        self.isTruncated = isTruncated
    }
}

public enum ArchiveTreeBuilder {
    public static let maximumEntries = 100_000
    public static let maximumDepth = 128

    public static func saturatingAdd(_ lhs: Int64, _ rhs: Int64) -> Int64 {
        let (result, overflow) = lhs.addingReportingOverflow(rhs)
        if overflow {
            return rhs >= 0 ? Int64.max : Int64.min
        }
        return result
    }

    private final class BuilderFolder {
        let name: String
        let relativePath: String
        let isHidden: Bool
        var modifiedDate: Date?
        var isEncrypted: Bool
        var childFolders: [String: BuilderFolder] = [:]
        var childFiles: [String: PreviewNode] = [:]

        init(name: String, relativePath: String, isHidden: Bool, modifiedDate: Date?, isEncrypted: Bool) {
            self.name = name
            self.relativePath = relativePath
            self.isHidden = isHidden
            self.modifiedDate = modifiedDate
            self.isEncrypted = isEncrypted
        }
    }

    public static func normalizedComponents(for rawPath: String) -> [String] {
        let unified = rawPath.replacingOccurrences(of: "\\", with: "/")
        var parts: [String] = []
        for slice in unified.split(separator: "/", omittingEmptySubsequences: true) {
            let part = String(slice)
            if part == "." || part == ".." {
                continue
            }
            parts.append(part)
        }
        return parts
    }

    public static func build(
        from rawEntries: [ArchiveRawEntry],
        showsHiddenFiles: Bool,
        sortField: FolderPreviewSortField,
        sortAscending: Bool,
        isTruncated: Bool = false
    ) -> (roots: [PreviewNode], summary: ArchiveTreeSummary) {
        let rootBucket = BuilderFolder(
            name: "",
            relativePath: "",
            isHidden: false,
            modifiedDate: nil,
            isEncrypted: false
        )
        var hasEncryptedEntries = false
        var effectiveTruncated = isTruncated
        let folderKindDescription = PreviewNode.resolvedKindDescription(for: .folder, name: "", isDirectory: true)
        var fileMetadataCache: [String: (type: UTType, kind: String)] = [:]

        for entry in rawEntries {
            if entry.isEncrypted {
                hasEncryptedEntries = true
            }

            let rawComponents = normalizedComponents(for: entry.path)
            guard !rawComponents.isEmpty else { continue }

            let components: [String]
            if rawComponents.count > maximumDepth {
                effectiveTruncated = true
                let head = rawComponents.prefix(maximumDepth - 1)
                let tail = rawComponents.dropFirst(maximumDepth - 1).joined(separator: "/")
                components = Array(head) + [tail]
            } else {
                components = rawComponents
            }

            let entryContainsHiddenComponent = components.contains(where: PreviewNode.isHiddenFilename)
            if !showsHiddenFiles && entryContainsHiddenComponent {
                continue
            }

            let looksLikeDirectory = entry.isDirectory || entry.path.hasSuffix("/") || entry.path.hasSuffix("\\")
            let folderCount = looksLikeDirectory ? components.count : (components.count - 1)

            var cursor = rootBucket
            var builtPath = ""

            if folderCount > 0 {
                for idx in 0..<folderCount {
                    let folderName = components[idx]
                    builtPath = builtPath.isEmpty ? folderName : "\(builtPath)/\(folderName)"
                    let isLastExplicitDir = looksLikeDirectory && idx == components.count - 1
                    if let existing = cursor.childFolders[folderName] {
                        if isLastExplicitDir, let date = entry.modifiedDate {
                            existing.modifiedDate = date
                        }
                        if isLastExplicitDir && entry.isEncrypted {
                            existing.isEncrypted = true
                        }
                        cursor = existing
                    } else {
                        let created = BuilderFolder(
                            name: folderName,
                            relativePath: builtPath,
                            isHidden: PreviewNode.isHiddenFilename(folderName),
                            modifiedDate: isLastExplicitDir ? entry.modifiedDate : nil,
                            isEncrypted: isLastExplicitDir ? entry.isEncrypted : false
                        )
                        cursor.childFolders[folderName] = created
                        cursor = created
                    }
                }
            }

            if !looksLikeDirectory, let filename = components.last {
                let filePath = builtPath.isEmpty ? filename : "\(builtPath)/\(filename)"
                let ext = (filename as NSString).pathExtension.lowercased()
                let metadata: (type: UTType, kind: String)
                if let cached = fileMetadataCache[ext] {
                    metadata = cached
                } else {
                    let inferredType = PreviewNode.inferredContentType(name: filename, isDirectory: false)
                    let kind = PreviewNode.resolvedKindDescription(for: inferredType, name: filename, isDirectory: false)
                    metadata = (inferredType, kind)
                    fileMetadataCache[ext] = metadata
                }
                let fileNode = PreviewNode(
                    name: filename,
                    relativePath: filePath,
                    fileURL: nil,
                    isDirectory: false,
                    isHidden: PreviewNode.isHiddenFilename(filename),
                    isEncrypted: entry.isEncrypted,
                    byteSize: entry.uncompressedSize,
                    modifiedDate: entry.modifiedDate,
                    contentType: metadata.type,
                    kindDescription: metadata.kind,
                    children: nil
                )
                cursor.childFiles[filename] = fileNode
            }
        }

        var totalFiles = 0
        var totalFolders = 0
        var totalBytes: Int64 = 0

        struct MaterializeFrame {
            let folder: BuilderFolder
            let visitedChildren: Bool
        }

        var stack: [MaterializeFrame] = [MaterializeFrame(folder: rootBucket, visitedChildren: false)]
        var materializedChildrenByFolder: [ObjectIdentifier: [PreviewNode]] = [:]

        while let frame = stack.popLast() {
            let folder = frame.folder
            if !frame.visitedChildren {
                stack.append(MaterializeFrame(folder: folder, visitedChildren: true))
                for sub in folder.childFolders.values {
                    stack.append(MaterializeFrame(folder: sub, visitedChildren: false))
                }
            } else {
                var list: [PreviewNode] = []
                list.reserveCapacity(folder.childFolders.count + folder.childFiles.count)

                for sub in folder.childFolders.values {
                    totalFolders += 1
                    let subChildren = materializedChildrenByFolder.removeValue(forKey: ObjectIdentifier(sub)) ?? []
                    var summedSize: Int64 = 0
                    var latestChildDate: Date?
                    for child in subChildren {
                        summedSize = ArchiveTreeBuilder.saturatingAdd(summedSize, child.byteSize ?? 0)
                        if let date = child.modifiedDate {
                            if let currentLatest = latestChildDate {
                                if date > currentLatest { latestChildDate = date }
                            } else {
                                latestChildDate = date
                            }
                        }
                    }
                    let folderNode = PreviewNode(
                        name: sub.name,
                        relativePath: sub.relativePath,
                        fileURL: nil,
                        isDirectory: true,
                        isHidden: sub.isHidden,
                        isEncrypted: sub.isEncrypted,
                        byteSize: summedSize,
                        modifiedDate: sub.modifiedDate ?? latestChildDate,
                        contentType: .folder,
                        kindDescription: folderKindDescription,
                        children: subChildren
                    )
                    list.append(folderNode)
                }

                for fileNode in folder.childFiles.values {
                    totalFiles += 1
                    totalBytes = ArchiveTreeBuilder.saturatingAdd(totalBytes, fileNode.byteSize ?? 0)
                    list.append(fileNode)
                }

                materializedChildrenByFolder[ObjectIdentifier(folder)] = PreviewNode.sorted(
                    list,
                    by: sortField,
                    ascending: sortAscending
                )
            }
        }

        let roots = materializedChildrenByFolder.removeValue(forKey: ObjectIdentifier(rootBucket)) ?? []
        let summary = ArchiveTreeSummary(
            fileCount: totalFiles,
            folderCount: totalFolders,
            totalUncompressedBytes: totalBytes,
            hasEncryptedEntries: hasEncryptedEntries,
            isTruncated: effectiveTruncated
        )
        return (roots, summary)
    }

    public static func resortTree(
        _ nodes: [PreviewNode],
        by field: FolderPreviewSortField,
        ascending: Bool
    ) -> [PreviewNode] {
        var stack: [PreviewNode] = nodes.filter(\.isDirectory)
        while let node = stack.popLast() {
            guard let children = node.children else { continue }
            for child in children where child.isDirectory {
                stack.append(child)
            }
            node.children = PreviewNode.sorted(children, by: field, ascending: ascending)
        }
        return PreviewNode.sorted(nodes, by: field, ascending: ascending)
    }
}
