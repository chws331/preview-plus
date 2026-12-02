//
//  CodePreviewView.swift
//  CodeQuickLook
//

import AppKit
import PreviewCore

@MainActor
final class CodePreviewView: NSView {
    static let preferredSize = NSSize(width: 820, height: 600)

    private static let byteFormatter: ByteCountFormatter = {
        let formatter = ByteCountFormatter()
        formatter.countStyle = .file
        return formatter
    }()

    private let headerBar = PreviewHeaderBarView()
    private let truncationBanner = TruncationBannerView()
    private var bannerHeightConstraint: NSLayoutConstraint!
    private let wrapButton = NSButton()
    private let copyButton = NSButton()

    private let scrollView = NSScrollView()
    private let textView: FocusSafeTextView = CodePreviewView.makeTextView()
    private var lineNumberRuler: LineNumberRulerView?

    private static func makeTextView() -> FocusSafeTextView {
        let textStorage = NSTextStorage()
        let layoutManager = NSLayoutManager()
        textStorage.addLayoutManager(layoutManager)
        let textContainer = NSTextContainer(
            containerSize: NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        )
        layoutManager.addTextContainer(textContainer)
        return FocusSafeTextView(frame: .zero, textContainer: textContainer)
    }

    private var availableDocumentSize: NSSize {
        let bounds = scrollView.contentView.bounds
        let insets = scrollView.contentView.contentInsets
        let width = max(200, bounds.width - insets.left - insets.right)
        let height = max(1, bounds.height - insets.top - insets.bottom)
        return NSSize(width: width, height: height)
    }

    private var currentSource = ""
    private var currentDescriptor = CodeLanguageCatalog.descriptor(forLanguageID: "text")
    private var wrapsLines = CodePreviewSettings.current.wrapsLines
    private var showsLineNumbers = CodePreviewSettings.current.showsLineNumbers
    private var copyFeedbackWork: DispatchWorkItem?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setupHierarchy()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setupHierarchy() {
        wantsLayer = true

        wrapButton.translatesAutoresizingMaskIntoConstraints = false
        wrapButton.bezelStyle = .accessoryBarAction
        wrapButton.font = .systemFont(ofSize: 11, weight: .medium)
        wrapButton.target = self
        wrapButton.action = #selector(toggleWrap(_:))

        copyButton.translatesAutoresizingMaskIntoConstraints = false
        copyButton.bezelStyle = .accessoryBarAction
        copyButton.title = PreviewPreferencesStore.localizedCore("Copy", comment: "Copy button")
        copyButton.font = .systemFont(ofSize: 11, weight: .medium)
        copyButton.target = self
        copyButton.action = #selector(copyAll(_:))

        headerBar.trailingStack.addArrangedSubview(wrapButton)
        headerBar.trailingStack.addArrangedSubview(copyButton)

        truncationBanner.isHidden = true
        bannerHeightConstraint = truncationBanner.heightAnchor.constraint(equalToConstant: 0)

        textView.isEditable = false
        textView.isSelectable = true
        textView.isRichText = true
        textView.allowsUndo = false
        textView.usesFindBar = true
        textView.textContainerInset = NSSize(width: 10, height: 12)
        textView.isVerticallyResizable = true
        textView.minSize = NSSize(width: 0, height: 0)
        textView.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)

        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.documentView = textView
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.borderType = .noBorder

        let ruler = LineNumberRulerView(scrollView: scrollView, textView: textView)
        scrollView.verticalRulerView = ruler
        scrollView.hasVerticalRuler = true
        self.lineNumberRuler = ruler

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleBoundsChanged(_:)),
            name: NSView.boundsDidChangeNotification,
            object: scrollView.contentView
        )
        scrollView.contentView.postsBoundsChangedNotifications = true

        addSubview(headerBar)
        addSubview(truncationBanner)
        addSubview(scrollView)

        NSLayoutConstraint.activate([
            headerBar.topAnchor.constraint(equalTo: topAnchor),
            headerBar.leadingAnchor.constraint(equalTo: leadingAnchor),
            headerBar.trailingAnchor.constraint(equalTo: trailingAnchor),

            truncationBanner.topAnchor.constraint(equalTo: headerBar.bottomAnchor),
            truncationBanner.leadingAnchor.constraint(equalTo: leadingAnchor),
            truncationBanner.trailingAnchor.constraint(equalTo: trailingAnchor),
            bannerHeightConstraint,

            scrollView.topAnchor.constraint(equalTo: truncationBanner.bottomAnchor),
            scrollView.leadingAnchor.constraint(equalTo: leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])
    }

    func display(
        url: URL,
        source: String,
        descriptor: CodeLanguageDescriptor,
        highlightResult: CodeHighlightResult,
        readResult: BoundedFileReadResult,
        palette: ResolvedThemePalette,
        settings: CodePreviewSettings
    ) {
        currentSource = source
        currentDescriptor = descriptor
        wrapsLines = settings.wrapsLines
        showsLineNumbers = settings.showsLineNumbers
        textView.hasUserClickedInside = false
        appearance = AppearanceMode.current.preferredNSAppearance

        let sizeText = Self.byteFormatter.string(fromByteCount: readResult.totalFileSize)
        let linesText = String.localizedStringWithFormat(
            PreviewPreferencesStore.localizedCore("%d lines", comment: "Line count"),
            highlightResult.lineCount
        )
        headerBar.configure(
            badge: descriptor.badge,
            title: url.lastPathComponent,
            subtitle: "\(descriptor.displayName) · \(linesText) · \(sizeText)",
            palette: palette
        )

        layer?.backgroundColor = palette.background.cgColor
        headerBar.layer?.backgroundColor = palette.background.cgColor
        textView.backgroundColor = palette.background
        scrollView.backgroundColor = palette.background

        lineNumberRuler?.gutterBackgroundColor = palette.codeBackground
        lineNumberRuler?.lineNumberColor = palette.secondaryText
        lineNumberRuler?.separatorColor = palette.separator
        lineNumberRuler?.lineNumberFont = .monospacedDigitSystemFont(
            ofSize: max(10, CGFloat(settings.fontSize) - 2),
            weight: .regular
        )
        lineNumberRuler?.updateThickness(forLineCount: highlightResult.lineCount)

        if readResult.isTruncated {
            truncationBanner.configure(displayedBytes: readResult.data.count, totalBytes: readResult.totalFileSize)
            truncationBanner.isHidden = false
            bannerHeightConstraint.isActive = false
        } else {
            truncationBanner.isHidden = true
            bannerHeightConstraint.isActive = true
        }

        textView.textStorage?.setAttributedString(highlightResult.attributedString)
        lineNumberRuler?.updateLineIndex(for: source)
        applyWrapAndRulerState()
        assert(QuickLookFirstResponderPolicy.claimsFirstResponderOnLoad == false)
    }

    private func applyWrapAndRulerState() {
        wrapButton.title = wrapsLines
            ? PreviewPreferencesStore.localizedCore("Wrap: On", comment: "Word wrap enabled")
            : PreviewPreferencesStore.localizedCore("Wrap: Off", comment: "Word wrap disabled")

        scrollView.hasVerticalRuler = showsLineNumbers
        scrollView.rulersVisible = showsLineNumbers

        let available = availableDocumentSize
        if wrapsLines {
            textView.isHorizontallyResizable = false
            textView.autoresizingMask = [.width]
            textView.minSize = available
            textView.textContainer?.widthTracksTextView = true
            textView.frame.size.width = available.width
            textView.textContainer?.containerSize = NSSize(
                width: available.width,
                height: .greatestFiniteMagnitude
            )
        } else {
            textView.isHorizontallyResizable = true
            textView.autoresizingMask = []
            textView.minSize = available
            textView.textContainer?.widthTracksTextView = false
            textView.textContainer?.containerSize = NSSize(
                width: CGFloat.greatestFiniteMagnitude,
                height: CGFloat.greatestFiniteMagnitude
            )
        }

        textView.sizeToFit()
        lineNumberRuler?.needsDisplay = true
    }

    override func layout() {
        super.layout()
        let available = availableDocumentSize
        if textView.minSize != available {
            textView.minSize = available
        }
        if wrapsLines {
            if abs(textView.frame.width - available.width) > 0.5 {
                textView.frame.size.width = available.width
                textView.textContainer?.containerSize = NSSize(
                    width: available.width,
                    height: .greatestFiniteMagnitude
                )
                textView.sizeToFit()
            }
        } else if textView.frame.width < available.width || textView.frame.height < available.height {
            textView.sizeToFit()
        }
        lineNumberRuler?.needsDisplay = true
    }

    @objc private func handleBoundsChanged(_ _: Notification) {
        lineNumberRuler?.needsDisplay = true
    }

    @objc private func toggleWrap(_ _: NSButton) {
        wrapsLines.toggle()
        var settings = CodePreviewSettings.current
        settings.wrapsLines = wrapsLines
        CodePreviewSettings.current = settings
        applyWrapAndRulerState()
    }

    @objc private func copyAll(_ _: NSButton) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        guard pasteboard.setString(currentSource, forType: .string) else {
            NSSound.beep()
            return
        }
        copyFeedbackWork?.cancel()
        copyButton.title = PreviewPreferencesStore.localizedCore("Copied", comment: "Copied confirmation")
        let work = DispatchWorkItem { [weak self] in
            self?.copyButton.title = PreviewPreferencesStore.localizedCore("Copy", comment: "Copy button")
        }
        copyFeedbackWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0, execute: work)
    }
}
