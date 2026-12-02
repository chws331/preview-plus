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

    private final class ActiveRequestTracker: @unchecked Sendable {
        private let lock = NSLock()
        private var requests: [URL: QLThumbnailGenerator.Request] = [:]

        func set(_ request: QLThumbnailGenerator.Request, for url: URL) {
            lock.lock()
            requests[url] = request
            lock.unlock()
        }

        func remove(for url: URL) {
            lock.lock()
            requests.removeValue(forKey: url)
            lock.unlock()
        }

        func cancelAll() {
            lock.lock()
            let current = Array(requests.values)
            requests.removeAll()
            lock.unlock()
            for req in current {
                QLThumbnailGenerator.shared.cancel(req)
            }
        }
    }

    private var typeIconCache: [String: NSImage] = [:]
    private let thumbnailCache: NSCache<NSString, NSImage> = {
        let cache = NSCache<NSString, NSImage>()
        cache.countLimit = 512
        cache.totalCostLimit = 32 * 1024 * 1024
        return cache
    }()
    private var inFlightRequests: [URL: InFlightEntry] = [:]
    private let activeRequestTracker = ActiveRequestTracker()

    public init() {}

    deinit {
        activeRequestTracker.cancelAll()
    }

    public func cancelAll() {
        activeRequestTracker.cancelAll()
        for entry in inFlightRequests.values {
            QLThumbnailGenerator.shared.cancel(entry.request)
        }
        inFlightRequests.removeAll()
    }

    public func clearCache() {
        cancelAll()
        thumbnailCache.removeAllObjects()
    }

    private func cacheKey(for node: PreviewNode, url: URL, pointSize: CGFloat) -> String {
        let mtime = Int(node.modifiedDate?.timeIntervalSinceReferenceDate ?? 0)
        return "\(url.path)|\(Int(pointSize.rounded()))|\(mtime)"
    }

    public func hasCachedThumbnail(for node: PreviewNode, pointSize: CGFloat = 18) -> Bool {
        guard let url = node.fileURL else { return false }
        return thumbnailCache.object(forKey: cacheKey(for: node, url: url, pointSize: pointSize) as NSString) != nil
    }

    public func icon(for node: PreviewNode, allowsThumbnails: Bool, pointSize: CGFloat = 18) -> NSImage {
        if allowsThumbnails,
           let url = node.fileURL,
           let cached = thumbnailCache.object(forKey: cacheKey(for: node, url: url, pointSize: pointSize) as NSString) {
            return cached
        }

        if node.isPackage, let url = node.fileURL {
            let pkgKey = "pkg:\(url.path)|\(Int(pointSize.rounded()))"
            if let cached = typeIconCache[pkgKey] {
                return cached
            }
            let rawIcon = NSWorkspace.shared.icon(forFile: url.path)
            let image = (rawIcon.copy() as? NSImage) ?? rawIcon
            image.size = NSSize(width: pointSize, height: pointSize)
            typeIconCache[pkgKey] = image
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

        let key = cacheKey(for: node, url: url, pointSize: pointSize)
        if let cached = thumbnailCache.object(forKey: key as NSString) {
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
        activeRequestTracker.set(request, for: url)

        QLThumbnailGenerator.shared.generateBestRepresentation(for: request) { [weak self] representation, _ in
            let cgImage = representation?.cgImage
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.activeRequestTracker.remove(for: url)
                guard let entry = self.inFlightRequests.removeValue(forKey: url) else { return }
                guard let cgImage else { return }
                let nsImage = NSImage(
                    cgImage: cgImage,
                    size: NSSize(width: pointSize, height: pointSize)
                )
                let cost = cgImage.bytesPerRow * cgImage.height
                self.thumbnailCache.setObject(nsImage, forKey: key as NSString, cost: cost)
                for cb in entry.completions {
                    cb(nsImage)
                }
            }
        }
    }
}
