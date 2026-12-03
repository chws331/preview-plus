//
//  DirectoryScanner.swift
//  PreviewCore
//

import Foundation
import ImageIO
import UniformTypeIdentifiers

public enum DirectoryScanner {
    public static let maximumSizingItemsPerDirectory = 100_000

    private static let listingResourceKeys: Set<URLResourceKey> = [
        .nameKey,
        .isDirectoryKey,
        .isPackageKey,
        .isSymbolicLinkKey,
        .isHiddenKey,
        .fileSizeKey,
        .totalFileSizeKey,
        .contentModificationDateKey,
        .contentTypeKey,
        .localizedTypeDescriptionKey
    ]

    private static let sizingResourceKeys: Set<URLResourceKey> = [
        .isRegularFileKey,
        .isSymbolicLinkKey,
        .totalFileSizeKey,
        .fileSizeKey
    ]

    public static func listChildren(
        of directoryURL: URL,
        relativePrefix: String = "",
        showsHiddenFiles: Bool,
        sortField: FolderPreviewSortField,
        sortAscending: Bool,
        includeImageDimensions: Bool
    ) throws -> [PreviewNode] {
        let options: FileManager.DirectoryEnumerationOptions = showsHiddenFiles
            ? []
            : [.skipsHiddenFiles]

        let urls = try FileManager.default.contentsOfDirectory(
            at: directoryURL,
            includingPropertiesForKeys: Array(listingResourceKeys),
            options: options
        )

        var nodes: [PreviewNode] = []
        nodes.reserveCapacity(urls.count)

        for itemURL in urls {
            try BackgroundWork.checkCancellation()

            let values = try? itemURL.resourceValues(forKeys: listingResourceKeys)
            let name = values?.name ?? itemURL.lastPathComponent
            let isHidden = (values?.isHidden ?? false) || PreviewNode.isHiddenFilename(name)
            if !showsHiddenFiles && isHidden {
                continue
            }

            let isSymlink = values?.isSymbolicLink ?? false
            let rawIsDir = values?.isDirectory ?? false
            let isPackage = values?.isPackage ?? false
            let isDirectory = rawIsDir && !isSymlink
            let contentType = values?.contentType
            let kindDescription = values?.localizedTypeDescription

            let byteSize: Int64?
            if isDirectory {
                byteSize = nil
            } else if let total = values?.totalFileSize {
                byteSize = Int64(total)
            } else if let plain = values?.fileSize {
                byteSize = Int64(plain)
            } else {
                byteSize = nil
            }

            let dimensions: PixelDimensions?
            if includeImageDimensions, !isDirectory, isImageType(contentType, filename: name) {
                dimensions = imageDimensions(for: itemURL)
            } else {
                dimensions = nil
            }

            let relativePath = relativePrefix.isEmpty ? name : "\(relativePrefix)/\(name)"

            let node = PreviewNode(
                name: name,
                relativePath: relativePath,
                fileURL: itemURL,
                isDirectory: isDirectory,
                isPackage: isPackage,
                isHidden: isHidden,
                isEncrypted: false,
                byteSize: byteSize,
                modifiedDate: values?.contentModificationDate,
                contentType: contentType,
                kindDescription: kindDescription,
                pixelDimensions: dimensions,
                children: nil
            )
            nodes.append(node)
        }

        return PreviewNode.sorted(nodes, by: sortField, ascending: sortAscending)
    }

    public static func isImageType(_ contentType: UTType?, filename: String) -> Bool {
        if let contentType, contentType.conforms(to: .image) {
            return true
        }
        let ext = (filename as NSString).pathExtension
        if !ext.isEmpty, let inferred = UTType(filenameExtension: ext), inferred.conforms(to: .image) {
            return true
        }
        return false
    }

    public static func imageDimensions(for url: URL) -> PixelDimensions? {
        let options: [CFString: Any] = [
            kCGImageSourceShouldCache: false
        ]
        guard let source = CGImageSourceCreateWithURL(url as CFURL, options as CFDictionary),
              let props = CGImageSourceCopyPropertiesAtIndex(source, 0, options as CFDictionary) as? [CFString: Any],
              let width = (props[kCGImagePropertyPixelWidth] as? NSNumber)?.intValue,
              let height = (props[kCGImagePropertyPixelHeight] as? NSNumber)?.intValue,
              width > 0,
              height > 0 else {
            return nil
        }
        let orientation = (props[kCGImagePropertyOrientation] as? NSNumber)?.intValue ?? 1
        if (5...8).contains(orientation) {
            return PixelDimensions(width: height, height: width)
        }
        return PixelDimensions(width: width, height: height)
    }

    public static func calculateRecursiveByteSize(
        of directoryURL: URL,
        maxVisitedItems: Int = maximumSizingItemsPerDirectory
    ) -> Int64? {
        guard !BackgroundWork.isCancelled else { return nil }
        guard let enumerator = FileManager.default.enumerator(
            at: directoryURL,
            includingPropertiesForKeys: Array(sizingResourceKeys),
            options: []
        ) else {
            return nil
        }

        var totalBytes: Int64 = 0
        var visited = 0

        for case let fileURL as URL in enumerator {
            visited += 1
            if visited & 127 == 0, BackgroundWork.isCancelled {
                return nil
            }
            if visited > maxVisitedItems {
                break
            }

            autoreleasepool {
                guard let values = try? fileURL.resourceValues(forKeys: sizingResourceKeys) else {
                    return
                }
                if values.isSymbolicLink == true {
                    return
                }
                if values.isRegularFile == true {
                    if let size = values.totalFileSize ?? values.fileSize {
                        totalBytes = ArchiveTreeBuilder.saturatingAdd(totalBytes, Int64(size))
                    }
                }
            }
        }

        return BackgroundWork.isCancelled ? nil : totalBytes
    }
}
