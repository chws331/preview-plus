//
//  PreviewViewController.swift
//  CodeQuickLook
//

import Cocoa
import PreviewCore
import Quartz

@MainActor
final class PreviewViewController: NSViewController, QLPreviewingController {
    private let previewView = CodePreviewView()

    override func loadView() {
        let container = NSView(frame: NSRect(origin: .zero, size: CodePreviewView.preferredSize))
        previewView.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(previewView)
        NSLayoutConstraint.activate([
            previewView.topAnchor.constraint(equalTo: container.topAnchor),
            previewView.bottomAnchor.constraint(equalTo: container.bottomAnchor),
            previewView.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            previewView.trailingAnchor.constraint(equalTo: container.trailingAnchor),
        ])
        view = container
        preferredContentSize = CodePreviewView.preferredSize
    }

    func preparePreviewOfFile(at url: URL) async throws {
        assert(QuickLookFirstResponderPolicy.claimsFirstResponderOnLoad == false)
        try IgnoredExtensionsSetting.guardNotIgnored(url: url, group: .code)

        let maxBytes = PreviewLimitsSetting.current.maxTextPreviewBytes
        let readResult = try BoundedFileReader.readPrefix(of: url, maxBytes: maxBytes)
        if BoundedFileReader.looksBinary(readResult.data) {
            throw CocoaError(.featureUnsupported)
        }

        loadViewIfNeeded()
        let source = BoundedFileReader.decodeUTF8Prefix(from: readResult.data, isTruncated: readResult.isTruncated)
        let descriptor = CodeLanguageCatalog.descriptor(for: url)
        let settings = CodePreviewSettings.current
        let scheme = AppearanceMode.current.resolvedColorScheme(for: view.effectiveAppearance)
        let palette = ThemeColorsSetting.current.resolvedPalette(for: scheme)

        let highlightResult = await Task.detached(priority: .userInitiated) {
            CodeSyntaxHighlighter.highlight(
                source: source,
                descriptor: descriptor,
                palette: palette,
                fontSize: CGFloat(settings.fontSize),
                tabWidth: settings.tabWidth
            )
        }.value

        preferredContentSize = CodePreviewView.preferredSize
        previewView.display(
            url: url,
            source: source,
            descriptor: descriptor,
            highlightResult: highlightResult,
            readResult: readResult,
            palette: palette,
            settings: settings
        )
    }
}
