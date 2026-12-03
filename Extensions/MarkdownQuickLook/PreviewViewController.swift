//
//  PreviewViewController.swift
//  MarkdownQuickLook
//

import Cocoa
import PreviewCore
import Quartz
import WebKit

private final class CursorRegionMessageProxy: NSObject, WKScriptMessageHandler {
    weak var owner: QuickLookWebView?

    func userContentController(
        _ userContentController: WKUserContentController,
        didReceive message: WKScriptMessage
    ) {
        guard message.frameInfo.isMainFrame else { return }
        owner?.updateCursorRegions(from: message.body)
    }
}

@MainActor
private final class CopyCodeMessageProxy: NSObject, WKScriptMessageHandler {
    func userContentController(
        _ userContentController: WKUserContentController,
        didReceive message: WKScriptMessage
    ) {
        guard message.frameInfo.isMainFrame,
              let text = message.body as? String else { return }
        PreviewPasteboard.copy(text, beepOnFailure: false)
    }
}

@MainActor
private final class QuickLookWebView: WKWebView {
    private struct CursorRegion {
        let rect: NSRect
        let cursor: NSCursor
    }

    private static let cursorRegionMessageName = "mdPreviewCursorRegions"
    static let copyCodeMessageName = "mdPreviewCopyCode"
    private static let maximumVisibleCursorRegions = 4_096
    private var cursorRegions: [CursorRegion] = []
    var onEffectiveAppearanceChanged: (() -> Void)?

    override init(frame: CGRect, configuration: WKWebViewConfiguration) {
        let messageProxy = CursorRegionMessageProxy()
        configuration.userContentController.add(
            messageProxy,
            name: Self.cursorRegionMessageName
        )
        configuration.userContentController.add(
            CopyCodeMessageProxy(),
            name: Self.copyCodeMessageName
        )
        configuration.userContentController.addUserScript(WKUserScript(
            source: Self.cursorRegionReportingScript,
            injectionTime: .atDocumentStart,
            forMainFrameOnly: true
        ))
        super.init(frame: frame, configuration: configuration)
        messageProxy.owner = self
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        onEffectiveAppearanceChanged?()
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if event.type == .keyDown,
           let responder = window?.firstResponder as? NSView,
           responder.isDescendant(of: self),
           let command = QuickLookEditingCommands.command(
               forCharactersIgnoringModifiers: event.charactersIgnoringModifiers,
               modifierFlags: event.modifierFlags.rawValue
           ) {
            let action: Selector
            switch command {
            case .selectAll:
                action = #selector(NSResponder.selectAll(_:))
            case .copy:
                action = #selector(NSText.copy(_:))
            }
            if tryToPerform(action, with: nil) {
                return true
            }
        }
        return super.performKeyEquivalent(with: event)
    }

    override func resetCursorRects() {
        super.resetCursorRects()
        for region in cursorRegions {
            let rect = region.rect.intersection(visibleRect)
            guard !rect.isNull, !rect.isEmpty else { continue }
            addCursorRect(rect, cursor: region.cursor)
        }
    }

    fileprivate func updateCursorRegions(from body: Any) {
        guard let rows = body as? [Any] else { return }

        cursorRegions = rows.prefix(Self.maximumVisibleCursorRegions).compactMap { row in
            guard let values = row as? [Any],
                  values.count == 5,
                  let kind = values[0] as? String,
                  let x = (values[1] as? NSNumber)?.doubleValue,
                  let y = (values[2] as? NSNumber)?.doubleValue,
                  let width = (values[3] as? NSNumber)?.doubleValue,
                  let height = (values[4] as? NSNumber)?.doubleValue,
                  [x, y, width, height].allSatisfy(\.isFinite),
                  width > 0,
                  height > 0 else { return nil }

            let localX = bounds.minX + x
            let localY = isFlipped ? bounds.minY + y : bounds.maxY - y - height
            let rect = NSRect(x: localX, y: localY, width: width, height: height)
                .intersection(bounds)
            guard !rect.isNull, !rect.isEmpty else { return nil }

            let cursor: NSCursor
            switch kind {
            case "text":
                cursor = .iBeam
            case "pointer":
                cursor = .pointingHand
            default:
                return nil
            }
            return CursorRegion(rect: rect, cursor: cursor)
        }

        window?.invalidateCursorRects(for: self)
    }

    fileprivate func clearCursorRegions() {
        cursorRegions = []
        window?.invalidateCursorRects(for: self)
    }

    private static let cursorRegionReportingScript = """
    (() => {
        const handler = window.webkit?.messageHandlers?.mdPreviewCursorRegions;
        if (!handler) return;

        const pointerSelector = [
            'a[href]',
            'button:not([disabled])',
            'summary',
            '[role="button"]',
            'input[type="checkbox"]:not([disabled])',
            'input[type="radio"]:not([disabled])',
            '.md-code-copy'
        ].join(',');
        const textExclusionSelector = [
            'a', 'button', 'input', 'select', 'textarea', 'summary',
            '[role="button"]', '.md-code-copy', '.mermaid-stage'
        ].join(',');

        let updateFrame = null;
        let resizeObserver = null;
        let observedArticle = null;
        const maximumVisibleRegions = 4096;

        const clipsOverflow = (value) => [
            'auto', 'scroll', 'hidden', 'clip', 'overlay'
        ].includes(value);

        const subtractRect = (rect, cut) => {
            const rectRight = rect[0] + rect[2];
            const rectBottom = rect[1] + rect[3];
            const cutRight = cut[0] + cut[2];
            const cutBottom = cut[1] + cut[3];
            const overlapLeft = Math.max(rect[0], cut[0]);
            const overlapTop = Math.max(rect[1], cut[1]);
            const overlapRight = Math.min(rectRight, cutRight);
            const overlapBottom = Math.min(rectBottom, cutBottom);
            if (overlapRight <= overlapLeft || overlapBottom <= overlapTop) return [rect];

            const pieces = [];
            if (overlapTop > rect[1]) pieces.push([rect[0], rect[1], rect[2], overlapTop - rect[1]]);
            if (overlapBottom < rectBottom) pieces.push([rect[0], overlapBottom, rect[2], rectBottom - overlapBottom]);
            if (overlapLeft > rect[0]) pieces.push([rect[0], overlapTop, overlapLeft - rect[0], overlapBottom - overlapTop]);
            if (overlapRight < rectRight) pieces.push([overlapRight, overlapTop, rectRight - overlapRight, overlapBottom - overlapTop]);
            return pieces;
        };

        const subtractRects = (rect, cuts) => {
            let pieces = [rect];
            for (const cut of cuts) {
                pieces = pieces.flatMap((piece) => subtractRect(piece, cut));
                if (pieces.length === 0) break;
            }
            return pieces;
        };

        const updateVisibleRegions = () => {
            updateFrame = null;
            const article = document.querySelector('article.markdown-body');
            if (!article) {
                handler.postMessage([]);
                return;
            }

            if (observedArticle !== article && window.ResizeObserver) {
                resizeObserver?.disconnect();
                resizeObserver = new ResizeObserver(scheduleViewportUpdate);
                resizeObserver.observe(article);
                observedArticle = article;
            }

            const viewportWidth = document.documentElement.clientWidth;
            const viewportHeight = document.documentElement.clientHeight;
            const styleCache = new Map();
            const clipCache = new Map();

            const styleFor = (element) => {
                let style = styleCache.get(element);
                if (!style) {
                    style = getComputedStyle(element);
                    styleCache.set(element, style);
                }
                return style;
            };

            const isRenderable = (element) => {
                const style = styleFor(element);
                return style.display !== 'none'
                    && style.visibility !== 'hidden'
                    && style.pointerEvents !== 'none';
            };

            const ancestorClip = (element) => {
                if (!element) return [0, 0, viewportWidth, viewportHeight];
                let cached = clipCache.get(element);
                if (cached !== undefined) return cached;

                const parentClip = element === article
                    ? [0, 0, viewportWidth, viewportHeight]
                    : ancestorClip(element.parentElement);
                if (parentClip === null) {
                    clipCache.set(element, null);
                    return null;
                }

                let left = parentClip[0];
                let top = parentClip[1];
                let right = parentClip[2];
                let bottom = parentClip[3];

                const style = styleFor(element);
                const clipsX = clipsOverflow(style.overflowX);
                const clipsY = clipsOverflow(style.overflowY);
                if (clipsX || clipsY) {
                    const bounds = element.getBoundingClientRect();
                    const clipLeft = bounds.left + element.clientLeft;
                    const clipTop = bounds.top + element.clientTop;
                    const clipRight = clipLeft + element.clientWidth;
                    const clipBottom = clipTop + element.clientHeight;
                    if (clipsX) {
                        left = Math.max(left, clipLeft);
                        right = Math.min(right, clipRight);
                    }
                    if (clipsY) {
                        top = Math.max(top, clipTop);
                        bottom = Math.min(bottom, clipBottom);
                    }
                    if (right <= left || bottom <= top) {
                        clipCache.set(element, null);
                        return null;
                    }
                }
                const resolved = [left, top, right, bottom];
                clipCache.set(element, resolved);
                return resolved;
            };

            const clipRect = (rect, startElement) => {
                if (rect.width <= 0 || rect.height <= 0
                    || rect.right <= 0 || rect.bottom <= 0
                    || rect.left >= viewportWidth || rect.top >= viewportHeight) {
                    return null;
                }
                const box = ancestorClip(startElement);
                if (!box) return null;
                const left = Math.max(rect.left, box[0]);
                const top = Math.max(rect.top, box[1]);
                const right = Math.min(rect.right, box[2]);
                const bottom = Math.min(rect.bottom, box[3]);
                if (right <= left || bottom <= top) return null;
                return [left, top, right - left, bottom - top];
            };

            const visiblePointerRects = [];
            const visibleTextRects = [];

            const processContainer = (container) => {
                if (container.matches?.(pointerSelector)) {
                    if (isRenderable(container) && container.getAttribute('aria-disabled') !== 'true') {
                        for (const rect of container.getClientRects()) {
                            const clipped = clipRect(rect, container.parentElement);
                            if (clipped) {
                                visiblePointerRects.push(...subtractRects(clipped, visiblePointerRects));
                            }
                        }
                    }
                }

                for (const element of container.querySelectorAll(pointerSelector)) {
                    if (visiblePointerRects.length >= maximumVisibleRegions) break;
                    if (!isRenderable(element) || element.getAttribute('aria-disabled') === 'true') continue;
                    for (const rect of element.getClientRects()) {
                        const clipped = clipRect(rect, element.parentElement);
                        if (!clipped) continue;
                        visiblePointerRects.push(...subtractRects(clipped, visiblePointerRects));
                    }
                }

                for (const code of container.querySelectorAll('pre > code')) {
                    if (!isRenderable(code)) continue;
                    const clipped = clipRect(code.getBoundingClientRect(), code.parentElement);
                    if (clipped) {
                        visibleTextRects.push(clipped);
                    }
                }

                const walker = document.createTreeWalker(container, NodeFilter.SHOW_TEXT);
                let node;
                while ((node = walker.nextNode())) {
                    if (!node.nodeValue || !node.nodeValue.trim()) continue;
                    const parent = node.parentElement;
                    if (!parent || parent.closest('pre > code') || parent.closest(textExclusionSelector) || !isRenderable(parent)) continue;
                    const style = styleFor(parent);
                    if (style.userSelect === 'none' || style.webkitUserSelect === 'none') continue;

                    const range = document.createRange();
                    range.selectNodeContents(node);
                    for (const rect of range.getClientRects()) {
                        const clipped = clipRect(rect, parent);
                        if (clipped) {
                            visibleTextRects.push(clipped);
                        }
                    }
                }
            };

            const topChildren = article.children;
            if (topChildren.length > 0) {
                for (const child of topChildren) {
                    const bounds = child.getBoundingClientRect();
                    if (bounds.bottom <= 0 || bounds.top >= viewportHeight
                        || bounds.right <= 0 || bounds.left >= viewportWidth) {
                        continue;
                    }
                    processContainer(child);
                }
            } else {
                processContainer(article);
            }

            const visible = visiblePointerRects.slice(0, maximumVisibleRegions).map((rect) => ['pointer', ...rect]);
            textRegions: for (const rect of visibleTextRects) {
                for (const piece of subtractRects(rect, visiblePointerRects)) {
                    if (visible.length >= maximumVisibleRegions) break textRegions;
                    visible.push(['text', ...piece]);
                }
            }
            handler.postMessage(visible);
        };

        function scheduleViewportUpdate() {
            if (updateFrame !== null) return;
            updateFrame = requestAnimationFrame(updateVisibleRegions);
        }

        addEventListener('scroll', scheduleViewportUpdate, true);
        addEventListener('resize', scheduleViewportUpdate);
        document.addEventListener('DOMContentLoaded', scheduleViewportUpdate, { once: true });
        document.addEventListener('load', scheduleViewportUpdate, true);
        document.addEventListener('error', scheduleViewportUpdate, true);
        document.addEventListener('toggle', scheduleViewportUpdate, true);
        for (const eventName of [
            'md-preview-math-rendered',
            'md-preview-hljs-rendered',
            'md-preview-mermaid-rendered'
        ]) {
            addEventListener(eventName, scheduleViewportUpdate);
        }
        document.fonts?.ready.then(scheduleViewportUpdate);
        scheduleViewportUpdate();
    })();
    """
}

@MainActor
final class PreviewViewController: NSViewController, QLPreviewingController, WKNavigationDelegate {
    private static let floatingButtonMinimumWidth: CGFloat = 70
    private static let floatingButtonHeight: CGFloat = 26
    private static let floatingButtonTrailingInset: CGFloat = 12
    private static let floatingButtonBottomInset: CGFloat = 10
    private static let floatingButtonVerticalClearance: CGFloat = 44

    private var webView: QuickLookWebView!
    private var copyButton: NSButton!
    private var copyFeedbackController: CopyButtonFeedbackController!
    private var truncationBanner: TruncationBannerView!
    private var currentNavigation: WKNavigation?
    private var markdownSource: String?
    private var currentAppearanceMode: AppearanceMode = .automatic
    private var isPreviewReady = false
    private var isPreviewVisible = false
    private var renderGeneration: UInt64 = 0
    private var activeRenderTask: Task<(readResult: BoundedFileReadResult, text: String, renderedHTML: String), Error>?

    override func loadView() {
        let rootView = NSView()

        truncationBanner = TruncationBannerView(frame: .zero)
        truncationBanner.setBannerVisible(false)
        rootView.addSubview(truncationBanner)

        webView = QuickLookWebView(
            frame: .zero,
            configuration: WKWebViewConfiguration()
        )
        webView.translatesAutoresizingMaskIntoConstraints = false
        webView.navigationDelegate = self
        webView.onEffectiveAppearanceChanged = { [weak self] in
            self?.handleEffectiveAppearanceChanged()
        }
        rootView.addSubview(webView)

        copyButton = makeCopyButton()
        copyFeedbackController = CopyButtonFeedbackController(button: copyButton)
        rootView.addSubview(copyButton, positioned: .above, relativeTo: webView)

        NSLayoutConstraint.activate([
            truncationBanner.topAnchor.constraint(equalTo: rootView.topAnchor),
            truncationBanner.leadingAnchor.constraint(equalTo: rootView.leadingAnchor),
            truncationBanner.trailingAnchor.constraint(equalTo: rootView.trailingAnchor),

            webView.topAnchor.constraint(equalTo: truncationBanner.bottomAnchor),
            webView.leadingAnchor.constraint(equalTo: rootView.leadingAnchor),
            webView.trailingAnchor.constraint(equalTo: rootView.trailingAnchor),
            webView.bottomAnchor.constraint(equalTo: rootView.bottomAnchor),

            copyButton.trailingAnchor.constraint(
                equalTo: rootView.safeAreaLayoutGuide.trailingAnchor,
                constant: -Self.floatingButtonTrailingInset
            ),
            copyButton.bottomAnchor.constraint(
                equalTo: rootView.safeAreaLayoutGuide.bottomAnchor,
                constant: -Self.floatingButtonBottomInset
            ),
            copyButton.widthAnchor.constraint(
                greaterThanOrEqualToConstant: Self.floatingButtonMinimumWidth
            ),
            copyButton.heightAnchor.constraint(equalToConstant: Self.floatingButtonHeight)
        ])

        view = rootView
        preferredContentSize = NSSize(
            width: PreviewTypography.preferredPageWidth,
            height: PreviewTypography.preferredPageWidth
        )
    }

    private func makeCopyButton() -> NSButton {
        let copyTitle = PreviewPreferencesStore.localizedCore("Copy", comment: "Quick Look copy button")
        let button = NSButton(
            image: copyButtonImage(symbolName: "document.on.document", description: copyTitle),
            target: self,
            action: #selector(copyMarkdownSource(_:))
        )
        button.translatesAutoresizingMaskIntoConstraints = false
        button.identifier = NSUserInterfaceItemIdentifier("QuickLookCopyMarkdown")
        button.title = copyTitle
        button.imagePosition = .imageLeading
        button.imageHugsTitle = false
        button.imageScaling = .scaleProportionallyDown
        button.controlSize = .small
        button.font = NSFont.systemFont(ofSize: 11, weight: .regular)
        button.showsBorderOnlyWhileMouseInside = false
        button.setContentHuggingPriority(.required, for: .horizontal)
        button.setContentCompressionResistancePriority(.required, for: .horizontal)
        button.bezelStyle = .accessoryBarAction
        #if compiler(>=6.2)
        if #available(macOS 26.0, *) {
            button.bezelStyle = .glass
            button.borderShape = .capsule
            button.tintProminence = .none
        }
        #endif
        button.isEnabled = false
        let copyMarkdownHelp = PreviewPreferencesStore.localizedCore(
            "Copy Markdown source to clipboard",
            comment: "Quick Look copy-all accessibility help"
        )
        button.setAccessibilityLabel(copyTitle)
        button.setAccessibilityHelp(copyMarkdownHelp)

        return button
    }

    private func copyButtonImage(symbolName: String, description: String) -> NSImage {
        let configuration = NSImage.SymbolConfiguration(pointSize: 10, weight: .regular)
        return NSImage(systemSymbolName: symbolName, accessibilityDescription: description)?
            .withSymbolConfiguration(configuration) ?? NSImage()
    }

    @objc private func copyMarkdownSource(_ _: NSButton) {
        guard isPreviewVisible, isPreviewReady, let markdownSource else {
            NSSound.beep()
            return
        }

        guard PreviewPasteboard.copy(markdownSource) else { return }
        copyFeedbackController.triggerCopiedFeedback()
    }

    override func viewWillAppear() {
        super.viewWillAppear()
        isPreviewVisible = true
        activatePreviewIfReady()
    }

    override func viewWillDisappear() {
        super.viewWillDisappear()
        isPreviewVisible = false
        activeRenderTask?.cancel()
        activeRenderTask = nil
        if currentNavigation != nil {
            webView.stopLoading()
            currentNavigation = nil
            isPreviewReady = false
        }
        copyButton.isEnabled = false
        copyFeedbackController.reset()
    }

    private func activatePreviewIfReady() {
        guard isPreviewVisible, isPreviewReady else { return }
        copyButton.isEnabled = true
        assert(QuickLookFirstResponderPolicy.claimsFirstResponderOnLoad == false)
    }

    private func updateWebViewBackground() {
        var resolvedColor: NSColor = .textBackgroundColor
        view.effectiveAppearance.performAsCurrentDrawingAppearance {
            resolvedColor = NSColor(cgColor: NSColor.textBackgroundColor.cgColor) ?? .textBackgroundColor
        }
        webView.underPageBackgroundColor = resolvedColor
    }

    private func syncAutomaticColorSchemeToWebView() {
        guard currentAppearanceMode == .automatic, isPreviewReady else { return }
        let scheme = currentAppearanceMode.resolvedColorScheme(for: view.effectiveAppearance)
        webView.evaluateJavaScript(
            "document.documentElement.setAttribute('data-mdp-color-scheme', '\(scheme.rawValue)');"
        )
    }

    private func handleEffectiveAppearanceChanged() {
        updateWebViewBackground()
        syncAutomaticColorSchemeToWebView()
    }

    func preparePreviewOfFile(at url: URL) async throws {
        assert(QuickLookFirstResponderPolicy.claimsFirstResponderOnLoad == false)
        try IgnoredExtensionsSetting.guardNotIgnored(url: url, group: .markdown)

        let target = PreviewTargetClassifier.classify(url: url)
        guard target == .markdown || target == .mermaid || target == .jupyterNotebook else {
            throw CocoaError(.featureUnsupported)
        }

        activeRenderTask?.cancel()
        renderGeneration &+= 1
        let generation = renderGeneration

        loadViewIfNeeded()
        markdownSource = nil

        let helpKey: String
        switch target {
        case .mermaid:
            helpKey = "Copy Mermaid source to clipboard"
        case .jupyterNotebook:
            helpKey = "Copy Jupyter Notebook JSON to clipboard"
        default:
            helpKey = "Copy Markdown source to clipboard"
        }
        copyButton.setAccessibilityHelp(
            PreviewPreferencesStore.localizedCore(helpKey, comment: "Quick Look copy-all accessibility help")
        )

        let appearanceMode = AppearanceMode.current
        currentAppearanceMode = appearanceMode
        view.appearance = appearanceMode.preferredNSAppearance
        updateWebViewBackground()
        let colorScheme = appearanceMode.resolvedColorScheme(for: view.effectiveAppearance)

        let maxBytes = PreviewLimitsSetting.current.maxTextPreviewBytes
        let documentFont = DocumentFontSetting.current
        let readerLayout = ReaderLayoutSetting.current
        let strictLineBreaks = StrictLineBreaksSetting.current
        let textAlignment = TextAlignmentSetting.current
        let clearance = Int(Self.floatingButtonVerticalClearance)
        let localAssetsBaseDirectory: URL? = (target == .markdown || target == .jupyterNotebook)
            ? url.deletingLastPathComponent()
            : nil

        let task = Task<(readResult: BoundedFileReadResult, text: String, renderedHTML: String), Error> {
            try await BackgroundWork.run(priority: .userInitiated) {
                try BackgroundWork.checkCancellation()
                let readLimit = target == .jupyterNotebook ? max(maxBytes, 4 * 1024 * 1024) : maxBytes
                let readResult = try BoundedFileReader.readPrefix(of: url, maxBytes: readLimit)
                let text = BoundedFileReader.decodeUTF8Prefix(from: readResult.data, isTruncated: readResult.isTruncated)
                try BackgroundWork.checkCancellation()

                let finalHTML: String
                switch target {
                case .mermaid:
                    finalHTML = MarkdownHTML.renderMermaidDocument(
                        source: text,
                        allowsScroll: true,
                        colorScheme: colorScheme,
                        documentFont: documentFont,
                        readerLayout: readerLayout,
                        textAlignment: textAlignment,
                        bottomClearance: clearance
                    ).html
                case .jupyterNotebook:
                    if let rendered = try? NotebookHTMLRenderer.render(
                        data: readResult.data,
                        allowsScroll: true,
                        colorScheme: colorScheme,
                        documentFont: documentFont,
                        readerLayout: readerLayout,
                        strictLineBreaks: strictLineBreaks,
                        textAlignment: textAlignment,
                        bottomClearance: clearance,
                        localAssetsBaseDirectory: localAssetsBaseDirectory
                    ) {
                        finalHTML = rendered.html
                    } else {
                        let fallbackBody = """
                        <pre class="nb-raw" data-mdp-plain-output="1"><code data-hljs-done="1">\(MarkdownHTML.htmlEscape(text))</code></pre>
                        """
                        finalHTML = MarkdownHTML.wrapDocument(
                            bodyHTML: fallbackBody,
                            source: nil,
                            containsMath: false,
                            containsMermaid: false,
                            containsCode: false,
                            allowsScroll: true,
                            contentWidth: .centered,
                            colorScheme: colorScheme,
                            documentFont: documentFont,
                            readerLayout: readerLayout,
                            textAlignment: textAlignment,
                            bottomClearance: clearance
                        ).html
                    }
                default:
                    finalHTML = MarkdownHTML.render(
                        markdown: text,
                        allowsScroll: true,
                        localAssetsBaseDirectory: localAssetsBaseDirectory,
                        colorScheme: colorScheme,
                        documentFont: documentFont,
                        readerLayout: readerLayout,
                        strictLineBreaks: strictLineBreaks,
                        textAlignment: textAlignment,
                        bottomClearance: clearance
                    ).html
                }

                try BackgroundWork.checkCancellation()
                return (readResult, text, finalHTML)
            }
        }
        activeRenderTask = task
        defer {
            if generation == renderGeneration {
                activeRenderTask = nil
            }
        }

        let payload = try await withTaskCancellationHandler(
            operation: { try await task.value },
            onCancel: { task.cancel() }
        )
        try Task.checkCancellation()
        guard generation == renderGeneration else { throw CancellationError() }

        if payload.readResult.isTruncated {
            truncationBanner.configure(
                displayedBytes: payload.readResult.data.count,
                totalBytes: payload.readResult.totalFileSize
            )
            truncationBanner.setBannerVisible(true)
        } else {
            truncationBanner.setBannerVisible(false)
        }

        preferredContentSize = NSSize(
            width: PreviewTypography.preferredPageWidth,
            height: PreviewTypography.preferredPageWidth
        )
        markdownSource = payload.text
        isPreviewReady = false
        copyFeedbackController.reset()
        copyButton.isEnabled = false
        webView.clearCursorRegions()
        currentNavigation = webView.loadHTMLString(payload.renderedHTML, baseURL: nil)
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        guard let navigation, navigation === currentNavigation else { return }
        currentNavigation = nil
        isPreviewReady = true
        syncAutomaticColorSchemeToWebView()
        activatePreviewIfReady()
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        guard navigation == nil || navigation === currentNavigation else { return }
        clearFailedNavigationState()
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        guard navigation == nil || navigation === currentNavigation else { return }
        clearFailedNavigationState()
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        clearFailedNavigationState()
    }

    private func clearFailedNavigationState() {
        currentNavigation = nil
        isPreviewReady = false
        copyButton.isEnabled = false
        webView.clearCursorRegions()
    }

    nonisolated static func pageFragment(of url: URL) -> String? {
        let string = url.absoluteString
        guard let prefix = ["about:blank#", "about:blank%23"].first(where: string.hasPrefix) else { return nil }
        let fragment = String(string.dropFirst(prefix.count))
        return fragment.removingPercentEncoding ?? fragment
    }

    func webView(
        _ webView: WKWebView,
        decidePolicyFor navigationAction: WKNavigationAction,
        decisionHandler: @escaping @MainActor @Sendable (WKNavigationActionPolicy) -> Void
    ) {
        guard navigationAction.navigationType == .linkActivated else {
            let urlString = navigationAction.request.url?.absoluteString
            if navigationAction.targetFrame?.isMainFrame == true,
               urlString == nil || urlString == "about:blank" {
                decisionHandler(.allow)
            } else {
                decisionHandler(.cancel)
            }
            return
        }
        guard let url = navigationAction.request.url else {
            decisionHandler(.cancel)
            return
        }

        if let fragment = Self.pageFragment(of: url) {
            decisionHandler(.cancel)
            webView.evaluateJavaScript("""
            (() => {
                const el = \(MarkdownHTML.fragmentTargetScript(id: fragment));
                if (el) el.scrollIntoView({ block: 'start' });
            })();
            """)
            return
        }

        decisionHandler(.cancel)
        let defaults = PreviewPreferencesStore.storageDefaults()
        let decision = ExternalLinkPolicy.decision(for: url, defaults: defaults)
        switch decision {
        case .blocked:
            return
        case .open:
            NSWorkspace.shared.open(url)
        case .confirm:
            guard let window = webView.window, window.attachedSheet == nil else { return }
            let alert = NSAlert()
            alert.messageText = String(
                format: PreviewPreferencesStore.localizedCore("Open external link “%@”?", comment: "External link confirmation"),
                url.scheme ?? ""
            )
            alert.informativeText = url.absoluteString
            alert.addButton(withTitle: PreviewPreferencesStore.localizedCore("Cancel", comment: "Cancel"))
            alert.addButton(withTitle: PreviewPreferencesStore.localizedCore("Open", comment: "Open link"))
            alert.addButton(withTitle: PreviewPreferencesStore.localizedCore("Always Allow", comment: "Always allow link scheme"))
            alert.beginSheetModal(for: window) { response in
                guard response == .alertSecondButtonReturn || response == .alertThirdButtonReturn else { return }
                if response == .alertThirdButtonReturn {
                    ExternalLinkPolicy.remember(url, defaults: defaults)
                }
                NSWorkspace.shared.open(url)
            }
        }
    }
}
