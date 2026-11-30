//
//  PreviewThumbnailLoader.swift
//  PreviewCore
//

import AppKit
import QuickLookThumbnailing
import UniformTypeIdentifiers

@MainActor
public final class PreviewThumbnailLoader {
    private var typeIconCache: [String: NSImage] = [:]
    private let thumbnailCache: NSCache<NSURL, NSImage> = {
        let cache = NSCache<NSURL, NSImage>()
        cache.countLimit = 512
        return cache
    }()
    private var inFlightRequests: [URL: QLThumbnailGenerator.Request] = [:]

    public init() {}

    public func cancelAll() {
        for request in inFlightRequests.values {
            QLThumbnailGenerator.shared.cancel(request)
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
            if let cached = thumbnailCache.object(forKey: url as NSURL) {
                return cached
            }
            let image = NSWorkspace.shared.icon(forFile: url.path)
            image.size = NSSize(width: pointSize, height: pointSize)
            thumbnailCache.setObject(image, forKey: url as NSURL)
            return image
        }

        let resolvedType = node.contentType
            ?? PreviewNode.inferredContentType(name: node.name, isDirectory: node.isExpandableFolder)
        let cacheKey = "\(resolvedType.identifier)#\(Int(pointSize))"
        if let cached = typeIconCache[cacheKey] {
            return cached
        }

        let icon = NSWorkspace.shared.icon(for: resolvedType)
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

        guard inFlightRequests[url] == nil else { return }

        let targetSize = CGSize(width: pointSize * 2, height: pointSize * 2)
        let request = QLThumbnailGenerator.Request(
            fileAt: url,
            size: targetSize,
            scale: max(scale, 1.0),
            representationTypes: .thumbnail
        )
        request.iconMode = true
        inFlightRequests[url] = request

        QLThumbnailGenerator.shared.generateBestRepresentation(for: request) { [weak self] representation, _ in
            let cgImage = representation?.cgImage
            Task { @MainActor [weak self] in
                guard let self else { return }
                guard self.inFlightRequests.removeValue(forKey: url) != nil else { return }
                guard let cgImage else { return }
                let nsImage = NSImage(
                    cgImage: cgImage,
                    size: NSSize(width: pointSize, height: pointSize)
                )
                self.thumbnailCache.setObject(nsImage, forKey: url as NSURL)
                completion(nsImage)
            }
        }
    }
}
