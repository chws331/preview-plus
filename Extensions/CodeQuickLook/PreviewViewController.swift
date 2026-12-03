//
//  PreviewViewController.swift
//  CodeQuickLook
//
//  Quick Look preview controller for source code, config files, and logs.
//

import Cocoa
import PreviewCore
import Quartz

@MainActor
final class PreviewViewController: NSViewController, QLPreviewingController {
    private let previewView = CodePreviewView()
    private var activeTask: Task<(readResult: BoundedFileReadResult, source: String, highlightResult: CodeHighlightResult), Error>?
    private var rehighlightTask: Task<Void, Never>?
    private var renderGeneration = 0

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

    override func viewWillDisappear() {
        super.viewWillDisappear()
        activeTask?.cancel()
        activeTask = nil
        rehighlightTask?.cancel()
        rehighlightTask = nil
    }

    func preparePreviewOfFile(at url: URL) async throws {
        assert(QuickLookFirstResponderPolicy.claimsFirstResponderOnLoad == false)
        try IgnoredExtensionsSetting.guardNotIgnored(url: url, group: .code)

        guard case .code(let languageID) = PreviewTargetClassifier.classify(url: url) else {
            throw CocoaError(.featureUnsupported)
        }

        loadViewIfNeeded()
        activeTask?.cancel()
        rehighlightTask?.cancel()
        rehighlightTask = nil
        renderGeneration += 1
        let generation = renderGeneration

        let maxBytes = PreviewLimitsSetting.current.maxTextPreviewBytes
        let descriptor = CodeLanguageCatalog.descriptor(forLanguageID: languageID)
        let settings = CodePreviewSettings.current
        let appearanceMode = AppearanceMode.current
        previewView.appearance = appearanceMode.preferredNSAppearance
        let colorScheme = appearanceMode.resolvedColorScheme(for: view.effectiveAppearance)
        let typography = CodeSyntaxHighlighter.precomputeTypography(
            fontSize: CGFloat(settings.fontSize),
            tabWidth: settings.tabWidth
        )

        let task = Task {
            try await BackgroundWork.run(priority: .userInitiated) { () throws -> (readResult: BoundedFileReadResult, source: String, highlightResult: CodeHighlightResult) in
                try BackgroundWork.checkCancellation()
                let ext = url.pathExtension.lowercased()
                let readResult: BoundedFileReadResult
                if ext == "ts" || ext == "mts" {
                    let probe = try BoundedFileReader.readPrefix(of: url, maxBytes: 4_096)
                    if BoundedFileReader.looksLikeMPEGTransportStream(probe.data)
                        || BoundedFileReader.looksBinary(probe.data) {
                        throw CocoaError(.featureUnsupported)
                    }
                    if !probe.isTruncated || maxBytes <= probe.data.count {
                        readResult = probe
                    } else {
                        readResult = try BoundedFileReader.readPrefix(of: url, maxBytes: maxBytes)
                        if BoundedFileReader.looksBinary(readResult.data) {
                            throw CocoaError(.featureUnsupported)
                        }
                    }
                } else {
                    let fullPrefix = try BoundedFileReader.readPrefix(of: url, maxBytes: maxBytes)
                    if BoundedFileReader.looksBinary(fullPrefix.data) {
                        throw CocoaError(.featureUnsupported)
                    }
                    readResult = fullPrefix
                }
                try BackgroundWork.checkCancellation()
                let source = BoundedFileReader.decodeUTF8Prefix(from: readResult.data, isTruncated: readResult.isTruncated)
                let highlightResult = CodeSyntaxHighlighter.highlight(
                    source: source,
                    descriptor: descriptor,
                    colorScheme: colorScheme,
                    fontSize: CGFloat(settings.fontSize),
                    tabWidth: settings.tabWidth,
                    precomputedFont: typography.font,
                    precomputedBoldFont: typography.boldFont,
                    precomputedTabInterval: typography.tabInterval
                )
                return (readResult, source, highlightResult)
            }
        }
        activeTask = task
        defer {
            if generation == renderGeneration {
                activeTask = nil
            }
        }

        let payload = try await withTaskCancellationHandler {
            try await task.value
        } onCancel: {
            task.cancel()
        }
        try Task.checkCancellation()
        guard generation == renderGeneration else { throw CancellationError() }

        preferredContentSize = CodePreviewView.preferredSize
        let source = payload.source
        previewView.onColorSchemeDidChange = { [weak self] newScheme in
            guard let self, generation == self.renderGeneration else { return }
            self.rehighlightTask?.cancel()
            self.rehighlightTask = Task { @MainActor [weak self] in
                guard let self else { return }
                let rehighlight = await BackgroundWork.run(priority: .userInitiated) {
                    CodeSyntaxHighlighter.highlight(
                        source: source,
                        descriptor: descriptor,
                        colorScheme: newScheme,
                        fontSize: CGFloat(settings.fontSize),
                        tabWidth: settings.tabWidth,
                        precomputedFont: typography.font,
                        precomputedBoldFont: typography.boldFont,
                        precomputedTabInterval: typography.tabInterval
                    )
                }
                guard !Task.isCancelled, generation == self.renderGeneration else { return }
                self.previewView.updateAttributedText(rehighlight.attributedString)
            }
        }
        previewView.display(
            url: url,
            source: payload.source,
            descriptor: descriptor,
            highlightResult: payload.highlightResult,
            readResult: payload.readResult,
            appearanceMode: appearanceMode,
            settings: settings
        )
    }
}
