//
//  CodePreviewView.swift
//  CodeQuickLook
//
//  Scrollable syntax-highlighted code view with optional line-number gutter.
//

import AppKit
import PreviewCore

@MainActor
final class CodePreviewView: NSView {
    static let preferredSize = NSSize(width: 820, height: 600)

    private let headerBar = PreviewHeaderBarView()
    private let truncationBanner = TruncationBannerView()
    private let wrapButton = NSButton()
    private let copyButton = NSButton()
    private var copyFeedbackController: CopyButtonFeedbackController?

    private let scrollView = NSScrollView()
    private let textView: FocusSafeTextView = CodePreviewView.makeTextView()
    private var lineNumberRuler: LineNumberRulerView?

    var onColorSchemeDidChange: ((PreviewColorScheme) -> Void)?

    private static func makeTextView() -> FocusSafeTextView {
        let textStorage = NSTextStorage()
        let layoutManager = NSLayoutManager()
        layoutManager.allowsNonContiguousLayout = true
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
    private var appearanceMode: AppearanceMode = .automatic
    private var lastResolvedScheme: PreviewColorScheme?
    private var wrapsLines = CodePreviewSettings.current.wrapsLines
    private var showsLineNumbers = CodePreviewSettings.current.showsLineNumbers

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
        copyButton.font = .systemFont(ofSize: 11, weight: .medium)
        copyButton.target = self
        copyButton.action = #selector(copyAll(_:))
        copyFeedbackController = CopyButtonFeedbackController(button: copyButton)

        headerBar.trailingStack.addArrangedSubview(wrapButton)
        headerBar.trailingStack.addArrangedSubview(copyButton)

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

            scrollView.topAnchor.constraint(equalTo: truncationBanner.bottomAnchor),
            scrollView.leadingAnchor.constraint(equalTo: leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateNativeSurfaceColors()
        let resolved = appearanceMode.resolvedColorScheme(for: effectiveAppearance)
        if appearanceMode == .automatic, let previous = lastResolvedScheme, previous != resolved {
            lastResolvedScheme = resolved
            onColorSchemeDidChange?(resolved)
        }
    }

    private func updateNativeSurfaceColors() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            layer?.backgroundColor = NSColor.textBackgroundColor.cgColor
            headerBar.layer?.backgroundColor = NSColor.windowBackgroundColor.cgColor
        }
        textView.backgroundColor = .textBackgroundColor
        scrollView.backgroundColor = .textBackgroundColor
        lineNumberRuler?.gutterBackgroundColor = .controlBackgroundColor
        lineNumberRuler?.lineNumberColor = .secondaryLabelColor
        lineNumberRuler?.separatorColor = .separatorColor
    }

    func display(
        url: URL,
        source: String,
        descriptor: CodeLanguageDescriptor,
        highlightResult: CodeHighlightResult,
        readResult: BoundedFileReadResult,
        appearanceMode: AppearanceMode,
        settings: CodePreviewSettings
    ) {
        currentSource = source
        self.appearanceMode = appearanceMode
        wrapsLines = settings.wrapsLines
        showsLineNumbers = settings.showsLineNumbers
        textView.hasUserClickedInside = false
        appearance = appearanceMode.preferredNSAppearance
        lastResolvedScheme = appearanceMode.resolvedColorScheme(for: effectiveAppearance)
        copyFeedbackController?.reset()

        let sizeText = PreviewFormatting.fileByteFormatter.string(fromByteCount: readResult.totalFileSize)
        let linesText = String.localizedStringWithFormat(
            PreviewPreferencesStore.localizedCore("%d lines", comment: "Line count"),
            highlightResult.lineCount
        )
        headerBar.configure(
            badge: descriptor.badge,
            title: url.lastPathComponent,
            subtitle: "\(descriptor.displayName) · \(linesText) · \(sizeText)"
        )

        updateNativeSurfaceColors()
        lineNumberRuler?.lineNumberFont = .monospacedDigitSystemFont(
            ofSize: max(10, CGFloat(settings.fontSize) - 2),
            weight: .regular
        )
        lineNumberRuler?.updateThickness(forLineCount: highlightResult.lineCount)

        if readResult.isTruncated {
            truncationBanner.configure(displayedBytes: readResult.data.count, totalBytes: readResult.totalFileSize)
        }
        truncationBanner.setBannerVisible(readResult.isTruncated)

        textView.textStorage?.setAttributedString(highlightResult.attributedString)
        lineNumberRuler?.updateLineIndex(for: source)
        applyWrapAndRulerState()
        scrollView.contentView.scroll(to: .zero)
        scrollView.reflectScrolledClipView(scrollView.contentView)
        assert(QuickLookFirstResponderPolicy.claimsFirstResponderOnLoad == false)
    }

    func updateAttributedText(_ attributedString: NSAttributedString) {
        let origin = scrollView.contentView.bounds.origin
        textView.textStorage?.setAttributedString(attributedString)
        applyWrapAndRulerState()
        scrollView.contentView.scroll(to: origin)
        scrollView.reflectScrolledClipView(scrollView.contentView)
    }

    private func wrappedContainerWidth(for availableWidth: CGFloat) -> CGFloat {
        max(1, availableWidth - textView.textContainerInset.width * 2)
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
            if textView.frame.height < available.height {
                textView.frame.size.height = available.height
            }
            textView.textContainer?.containerSize = NSSize(
                width: wrappedContainerWidth(for: available.width),
                height: .greatestFiniteMagnitude
            )
        } else {
            textView.isHorizontallyResizable = true
            textView.autoresizingMask = []
            textView.minSize = available
            textView.textContainer?.widthTracksTextView = false
            textView.textContainer?.containerSize = NSSize(
                width: CGFloat.greatestFiniteMagnitude,
                height: .greatestFiniteMagnitude
            )
            if textView.frame.width < available.width || textView.frame.height < available.height {
                textView.frame.size.width = max(textView.frame.width, available.width)
                textView.frame.size.height = max(textView.frame.height, available.height)
            }
        }

        if let layoutManager = textView.layoutManager, let textContainer = textView.textContainer {
            layoutManager.ensureLayout(forBoundingRect: scrollView.documentVisibleRect, in: textContainer)
        }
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
                    width: wrappedContainerWidth(for: available.width),
                    height: .greatestFiniteMagnitude
                )
            }
            if textView.frame.height < available.height {
                textView.frame.size.height = available.height
            }
        } else {
            if textView.frame.width < available.width || textView.frame.height < available.height {
                textView.frame.size.width = max(textView.frame.width, available.width)
                textView.frame.size.height = max(textView.frame.height, available.height)
            }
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
        guard PreviewPasteboard.copy(currentSource) else { return }
        copyFeedbackController?.triggerCopiedFeedback()
    }
}
