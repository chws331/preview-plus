//
//  PreviewViewController.swift
//  DataQuickLook
//
//  Quick Look preview controller for JSON, JSONL, Plist, Provisioning Profiles, TSV/PSV/DSV, and SQLite.
//

import Cocoa
import PreviewCore
import Quartz

@MainActor
private final class RawDataFallbackView: NSView {
    private let headerBar = PreviewHeaderBarView()
    private let truncationBanner = TruncationBannerView()
    private let scrollView = NSScrollView()
    private let textView: FocusSafeTextView = RawDataFallbackView.makeTextView()

    private static func makeTextView() -> FocusSafeTextView {
        let storage = NSTextStorage()
        let layoutManager = NSLayoutManager()
        layoutManager.allowsNonContiguousLayout = true
        storage.addLayoutManager(layoutManager)
        let container = NSTextContainer(
            containerSize: NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        )
        layoutManager.addTextContainer(container)
        return FocusSafeTextView(frame: .zero, textContainer: container)
    }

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

        textView.isEditable = false
        textView.isSelectable = true
        textView.allowsUndo = false
        textView.font = .monospacedSystemFont(ofSize: 12.5, weight: .regular)
        textView.textContainerInset = NSSize(width: 12, height: 12)
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.autoresizingMask = [.width]
        textView.minSize = NSSize(width: 200, height: 100)
        textView.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        textView.textContainer?.widthTracksTextView = true

        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.documentView = textView
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.borderType = .noBorder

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
    }

    override func layout() {
        super.layout()
        let contentBounds = scrollView.contentView.bounds
        let width = max(200, contentBounds.width)
        if abs(textView.frame.width - width) > 0.5 {
            textView.frame.size.width = width
            textView.textContainer?.containerSize = NSSize(
                width: max(1, width - textView.textContainerInset.width * 2),
                height: .greatestFiniteMagnitude
            )
        }
    }

    private func updateNativeSurfaceColors() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            layer?.backgroundColor = NSColor.textBackgroundColor.cgColor
            headerBar.layer?.backgroundColor = NSColor.windowBackgroundColor.cgColor
        }
        textView.backgroundColor = .textBackgroundColor
        textView.textColor = .labelColor
        scrollView.backgroundColor = .textBackgroundColor
    }

    func display(
        url: URL,
        format: PreviewDataFormat,
        readResult: BoundedFileReadResult,
        text: String,
        appearanceMode: AppearanceMode
    ) {
        appearance = appearanceMode.preferredNSAppearance
        textView.hasUserClickedInside = false
        let sizeText = PreviewFormatting.fileByteFormatter.string(fromByteCount: readResult.totalFileSize)
        headerBar.configure(
            badge: format.badgeTitle,
            title: url.lastPathComponent,
            subtitle: sizeText
        )
        updateNativeSurfaceColors()

        if readResult.isTruncated {
            truncationBanner.configure(displayedBytes: readResult.data.count, totalBytes: readResult.totalFileSize)
            truncationBanner.setBannerVisible(true)
        } else {
            truncationBanner.setBannerVisible(false)
        }

        let width = max(200, scrollView.contentView.bounds.width > 0 ? scrollView.contentView.bounds.width : bounds.width)
        textView.frame.size.width = width
        textView.textContainer?.containerSize = NSSize(
            width: max(1, width - textView.textContainerInset.width * 2),
            height: .greatestFiniteMagnitude
        )
        textView.string = text
        if let layoutManager = textView.layoutManager, let textContainer = textView.textContainer {
            layoutManager.ensureLayout(forBoundingRect: scrollView.documentVisibleRect, in: textContainer)
        }
        scrollView.contentView.scroll(to: .zero)
        scrollView.reflectScrolledClipView(scrollView.contentView)
    }
}

@MainActor
final class PreviewViewController: NSViewController, QLPreviewingController {
    private static let preferredSize = NSSize(width: 820, height: 560)

    private weak var activeView: NSView?
    private lazy var treeView = StructuredTreePreviewView()
    private lazy var tableView = TabularDataPreviewView()
    private lazy var sqliteView = SQLitePreviewView()
    private lazy var fallbackView = RawDataFallbackView()

    private var activeTask: Task<Void, Error>?
    private var renderGeneration = 0

    override func loadView() {
        let container = NSView(frame: NSRect(origin: .zero, size: Self.preferredSize))
        view = container
        preferredContentSize = Self.preferredSize
    }

    override func viewWillDisappear() {
        super.viewWillDisappear()
        activeTask?.cancel()
        activeTask = nil
        sqliteView.cancelPendingQueries()
    }

    override func viewDidDisappear() {
        super.viewDidDisappear()
        sqliteView.cancelPendingQueries()
    }

    private func showChildView(_ target: NSView) {
        guard activeView !== target else { return }
        if activeView === sqliteView {
            sqliteView.cancelPendingQueries()
        }
        activeView?.removeFromSuperview()
        target.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(target)
        NSLayoutConstraint.activate([
            target.topAnchor.constraint(equalTo: view.topAnchor),
            target.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            target.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            target.trailingAnchor.constraint(equalTo: view.trailingAnchor),
        ])
        activeView = target
    }

    private func showRawFallback(
        url: URL,
        format: PreviewDataFormat,
        readResult: BoundedFileReadResult,
        text: String,
        appearanceMode: AppearanceMode
    ) {
        showChildView(fallbackView)
        fallbackView.display(
            url: url,
            format: format,
            readResult: readResult,
            text: text,
            appearanceMode: appearanceMode
        )
    }

    func preparePreviewOfFile(at url: URL) async throws {
        assert(QuickLookFirstResponderPolicy.claimsFirstResponderOnLoad == false)
        try IgnoredExtensionsSetting.guardNotIgnored(url: url, group: .data)

        guard case .data(let format) = PreviewTargetClassifier.classify(url: url) else {
            throw CocoaError(.featureUnsupported)
        }

        loadViewIfNeeded()
        preferredContentSize = Self.preferredSize
        activeTask?.cancel()
        renderGeneration += 1
        let generation = renderGeneration

        let limits = PreviewLimitsSetting.current
        let dataSettings = DataPreviewSettings.current
        let appearanceMode = AppearanceMode.current

        let task = Task { @MainActor [weak self] in
            guard let self else { throw CancellationError() }
            switch format {
            case .json:
                let readResult = try await BackgroundWork.run(priority: .userInitiated) {
                    try BoundedFileReader.readPrefix(of: url, maxBytes: limits.maxTextPreviewBytes)
                }
                try Task.checkCancellation()
                if readResult.isTruncated {
                    let prefix = await BackgroundWork.run(priority: .userInitiated) {
                        BoundedFileReader.decodeUTF8Prefix(from: readResult.data, isTruncated: true)
                    }
                    try Task.checkCancellation()
                    guard generation == self.renderGeneration else { throw CancellationError() }
                    self.showRawFallback(
                        url: url,
                        format: format,
                        readResult: readResult,
                        text: prefix,
                        appearanceMode: appearanceMode
                    )
                    return
                }
                do {
                    let root = try await BackgroundWork.run(priority: .userInitiated) {
                        let node = try StructuredDataNode.parseJSON(data: readResult.data)
                        node.prewarm(depth: dataSettings.jsonDefaultExpandDepth, maxNodes: 2_000)
                        return node
                    }
                    try Task.checkCancellation()
                    guard generation == self.renderGeneration else { throw CancellationError() }
                    self.showChildView(self.treeView)
                    self.treeView.display(
                        url: url,
                        format: format,
                        root: root,
                        readResult: readResult,
                        appearanceMode: appearanceMode,
                        defaultExpandDepth: dataSettings.jsonDefaultExpandDepth
                    )
                } catch is CancellationError {
                    throw CancellationError()
                } catch {
                    guard generation == self.renderGeneration else { throw CancellationError() }
                    let prefix = BoundedFileReader.decodeUTF8Prefix(from: readResult.data, isTruncated: readResult.isTruncated)
                    self.showRawFallback(
                        url: url,
                        format: format,
                        readResult: readResult,
                        text: prefix,
                        appearanceMode: appearanceMode
                    )
                }

            case .jsonLines:
                let readResult = try await BackgroundWork.run(priority: .userInitiated) {
                    try BoundedFileReader.readPrefix(of: url, maxBytes: limits.maxTextPreviewBytes)
                }
                try Task.checkCancellation()
                do {
                    let (root, isRowTruncated) = try await BackgroundWork.run(priority: .userInitiated) { () throws -> (StructuredDataNode, Bool) in
                        let text = BoundedFileReader.decodeUTF8Prefix(from: readResult.data, isTruncated: readResult.isTruncated)
                        let parsed = try StructuredDataNode.parseJSONLines(text: text, maxLines: limits.maxDataTableRows)
                        parsed.root.prewarm(depth: dataSettings.jsonDefaultExpandDepth, maxNodes: 2_000)
                        return parsed
                    }
                    try Task.checkCancellation()
                    guard generation == self.renderGeneration else { throw CancellationError() }
                    self.showChildView(self.treeView)
                    self.treeView.display(
                        url: url,
                        format: format,
                        root: root,
                        readResult: readResult,
                        appearanceMode: appearanceMode,
                        defaultExpandDepth: dataSettings.jsonDefaultExpandDepth,
                        isRowTruncated: isRowTruncated
                    )
                } catch is CancellationError {
                    throw CancellationError()
                } catch {
                    guard generation == self.renderGeneration else { throw CancellationError() }
                    let prefix = BoundedFileReader.decodeUTF8Prefix(from: readResult.data, isTruncated: readResult.isTruncated)
                    self.showRawFallback(
                        url: url,
                        format: format,
                        readResult: readResult,
                        text: prefix,
                        appearanceMode: appearanceMode
                    )
                }

            case .plist, .provisioningProfile:
                let readLimit = max(limits.maxTextPreviewBytes, 4 * 1024 * 1024)
                let readResult = try await BackgroundWork.run(priority: .userInitiated) {
                    try BoundedFileReader.readPrefix(of: url, maxBytes: readLimit)
                }
                try Task.checkCancellation()
                do {
                    let root = try await BackgroundWork.run(priority: .userInitiated) {
                        let node = format == .provisioningProfile
                            ? try StructuredDataNode.parseProvisioningProfile(data: readResult.data)
                            : try StructuredDataNode.parsePropertyList(data: readResult.data)
                        node.prewarm(depth: dataSettings.jsonDefaultExpandDepth, maxNodes: 2_000)
                        return node
                    }
                    try Task.checkCancellation()
                    guard generation == self.renderGeneration else { throw CancellationError() }
                    self.showChildView(self.treeView)
                    self.treeView.display(
                        url: url,
                        format: format,
                        root: root,
                        readResult: readResult,
                        appearanceMode: appearanceMode,
                        defaultExpandDepth: dataSettings.jsonDefaultExpandDepth
                    )
                } catch is CancellationError {
                    throw CancellationError()
                } catch {
                    guard generation == self.renderGeneration else { throw CancellationError() }
                    if !BoundedFileReader.looksBinary(readResult.data) {
                        let prefix = BoundedFileReader.decodeUTF8Prefix(from: readResult.data, isTruncated: readResult.isTruncated)
                        self.showRawFallback(
                            url: url,
                            format: format,
                            readResult: readResult,
                            text: prefix,
                            appearanceMode: appearanceMode
                        )
                    } else {
                        throw error
                    }
                }

            case .tsv, .psv, .dsv:
                let (readResult, table) = try await BackgroundWork.run(priority: .userInitiated) { () throws -> (BoundedFileReadResult, CSVTable) in
                    let readResult = try BoundedFileReader.readPrefix(of: url, maxBytes: limits.maxTextPreviewBytes)
                    try BackgroundWork.checkCancellation()
                    let text = BoundedFileReader.decodeUTF8Prefix(from: readResult.data, isTruncated: readResult.isTruncated)
                    let delimiter: Character
                    switch format {
                    case .tsv: delimiter = "\t"
                    case .psv: delimiter = "|"
                    default: delimiter = CSVParser.detectDelimiter(in: text)
                    }
                    let table = CSVParser.parse(
                        text: text,
                        delimiter: delimiter,
                        firstRowIsHeader: dataSettings.csvFirstRowIsHeader,
                        maxRows: limits.maxDataTableRows
                    )
                    return (readResult, table)
                }
                try Task.checkCancellation()
                guard generation == self.renderGeneration else { throw CancellationError() }
                self.showChildView(self.tableView)
                self.tableView.display(
                    url: url,
                    format: format,
                    table: table,
                    readResult: readResult,
                    appearanceMode: appearanceMode
                )

            case .sqlite:
                let maxSQLiteRows = limits.maxSQLitePreviewRows
                let (tables, initialQuery, initialError) = try await BackgroundWork.run(priority: .userInitiated) {
                    try SQLiteReader.inspectDatabase(at: url, maxRows: maxSQLiteRows)
                }
                try Task.checkCancellation()
                guard generation == self.renderGeneration else { throw CancellationError() }
                self.showChildView(self.sqliteView)
                self.sqliteView.display(
                    url: url,
                    tables: tables,
                    initialQuery: initialQuery,
                    initialError: initialError,
                    maxRows: maxSQLiteRows,
                    appearanceMode: appearanceMode
                )
            }
        }
        activeTask = task
        defer {
            if generation == renderGeneration {
                activeTask = nil
            }
        }

        try await withTaskCancellationHandler {
            try await task.value
        } onCancel: {
            task.cancel()
        }
    }
}
