//
//  PreviewThumbnailLoader.swift
//  PreviewCore
//

import AppKit
import QuickLookThumbnailing
import UniformTypeIdentifiers

@MainActor
public final class PreviewThumbnailLoader {
    private struct InFlightEntry {
        let request: QLThumbnailGenerator.Request
        var completions: [@MainActor (NSImage) -> Void]
    }

    private var typeIconCache: [String: NSImage] = [:]
    private let thumbnailCache: NSCache<NSURL, NSImage> = {
        let cache = NSCache<NSURL, NSImage>()
        cache.countLimit = 512
        cache.totalCostLimit = 32 * 1024 * 1024
        return cache
    }()
    private var inFlightRequests: [URL: InFlightEntry] = [:]

    public init() {}

    public func cancelAll() {
        for entry in inFlightRequests.values {
            QLThumbnailGenerator.shared.cancel(entry.request)
        }
        inFlightRequests.removeAll()
    }

    public func icon(for node: PreviewNode, allowsThumbnails: Bool, pointSize: CGFloat = 18) -> NSImage {
        if allowsThumbnails,
           let url = node.fileURL,
           let cached = thumbnailCache.object(forKey: url as NSURL) {
            return cached
        }

        if node.isPackage, let url = node.fileURL {
            if allowsThumbnails, let cached = thumbnailCache.object(forKey: url as NSURL) {
                return cached
            }
            let rawIcon = NSWorkspace.shared.icon(forFile: url.path)
            let image = (rawIcon.copy() as? NSImage) ?? rawIcon
            image.size = NSSize(width: pointSize, height: pointSize)
            if allowsThumbnails {
                let cost = Int(pointSize * pointSize * 16)
                thumbnailCache.setObject(image, forKey: url as NSURL, cost: cost)
            }
            return image
        }

        let resolvedType = node.contentType
            ?? PreviewNode.inferredContentType(name: node.name, isDirectory: node.isExpandableFolder)
        let cacheKey = "\(resolvedType.identifier)#\(Int(pointSize))"
        if let cached = typeIconCache[cacheKey] {
            return cached
        }

        let rawIcon = NSWorkspace.shared.icon(for: resolvedType)
        let icon = (rawIcon.copy() as? NSImage) ?? rawIcon
        icon.size = NSSize(width: pointSize, height: pointSize)
        typeIconCache[cacheKey] = icon
        return icon
    }

    public func isEligibleForThumbnail(_ node: PreviewNode) -> Bool {
        guard node.fileURL != nil, !node.isDirectory else { return false }
        guard let type = node.contentType else { return false }
        return type.conforms(to: .image)
            || type.conforms(to: .movie)
            || type.conforms(to: .audiovisualContent)
            || type.conforms(to: .pdf)
    }

    public func requestThumbnailIfNeeded(
        for node: PreviewNode,
        scale: CGFloat,
        pointSize: CGFloat = 18,
        completion: @escaping @MainActor (NSImage) -> Void
    ) {
        guard isEligibleForThumbnail(node),
              let url = node.fileURL else { return }

        if let cached = thumbnailCache.object(forKey: url as NSURL) {
            completion(cached)
            return
        }

        if var existing = inFlightRequests[url] {
            existing.completions.append(completion)
            inFlightRequests[url] = existing
            return
        }

        let targetSize = CGSize(width: pointSize * 2, height: pointSize * 2)
        let request = QLThumbnailGenerator.Request(
            fileAt: url,
            size: targetSize,
            scale: max(scale, 1.0),
            representationTypes: .thumbnail
        )
        request.iconMode = true
        inFlightRequests[url] = InFlightEntry(request: request, completions: [completion])

        QLThumbnailGenerator.shared.generateBestRepresentation(for: request) { [weak self] representation, _ in
            let cgImage = representation?.cgImage
            Task { @MainActor [weak self] in
                guard let self else { return }
                guard let entry = self.inFlightRequests.removeValue(forKey: url) else { return }
                guard let cgImage else { return }
                let nsImage = NSImage(
                    cgImage: cgImage,
                    size: NSSize(width: pointSize, height: pointSize)
                )
                let cost = cgImage.bytesPerRow * cgImage.height
                self.thumbnailCache.setObject(nsImage, forKey: url as NSURL, cost: cost)
                for cb in entry.completions {
                    cb(nsImage)
                }
            }
        }
    }
}
