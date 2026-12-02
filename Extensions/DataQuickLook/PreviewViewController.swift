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
final class PreviewViewController: NSViewController, QLPreviewingController {
    private static let preferredSize = NSSize(width: 820, height: 560)

    private weak var activeView: NSView?
    private lazy var treeView = StructuredTreePreviewView()
    private lazy var tableView = TabularDataPreviewView()
    private lazy var sqliteView = SQLitePreviewView()
    private lazy var fallbackScrollView = NSScrollView()
    private lazy var fallbackTextView = FocusSafeTextView(
        frame: NSRect(origin: .zero, size: NSSize(width: 820, height: 560))
    )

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

    private func showRawFallback(text: String, appearanceMode: AppearanceMode) {
        fallbackScrollView.appearance = appearanceMode.preferredNSAppearance
        fallbackTextView.isEditable = false
        fallbackTextView.isSelectable = true
        fallbackTextView.allowsUndo = false
        fallbackTextView.hasUserClickedInside = false
        fallbackTextView.backgroundColor = .textBackgroundColor
        fallbackTextView.textColor = .labelColor
        fallbackTextView.font = .monospacedSystemFont(ofSize: 12.5, weight: .regular)
        fallbackTextView.textContainerInset = NSSize(width: 12, height: 12)
        fallbackTextView.isVerticallyResizable = true
        fallbackTextView.isHorizontallyResizable = true
        fallbackTextView.autoresizingMask = [.width]
        fallbackTextView.minSize = NSSize(width: 200, height: 100)
        fallbackTextView.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        fallbackTextView.textContainer?.widthTracksTextView = true
        fallbackTextView.frame = NSRect(origin: .zero, size: Self.preferredSize)
        fallbackTextView.string = text
        fallbackTextView.sizeToFit()

        fallbackScrollView.documentView = fallbackTextView
        fallbackScrollView.hasVerticalScroller = true
        fallbackScrollView.hasHorizontalScroller = true
        fallbackScrollView.autohidesScrollers = true
        fallbackScrollView.borderType = .noBorder
        fallbackScrollView.backgroundColor = .textBackgroundColor

        showChildView(fallbackScrollView)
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
                do {
                    let root = try await BackgroundWork.run(priority: .userInitiated) {
                        try StructuredDataNode.parseJSON(data: readResult.data)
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
                    self.showRawFallback(text: prefix, appearanceMode: appearanceMode)
                }

            case .jsonLines:
                let readResult = try await BackgroundWork.run(priority: .userInitiated) {
                    try BoundedFileReader.readPrefix(of: url, maxBytes: limits.maxTextPreviewBytes)
                }
                try Task.checkCancellation()
                do {
                    let (root, isRowTruncated) = try await BackgroundWork.run(priority: .userInitiated) { () throws -> (StructuredDataNode, Bool) in
                        let text = BoundedFileReader.decodeUTF8Prefix(from: readResult.data, isTruncated: readResult.isTruncated)
                        return try StructuredDataNode.parseJSONLines(text: text, maxLines: limits.maxDataTableRows)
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
                    self.showRawFallback(text: prefix, appearanceMode: appearanceMode)
                }

            case .plist, .provisioningProfile:
                let readLimit = max(limits.maxTextPreviewBytes, 4 * 1024 * 1024)
                let readResult = try await BackgroundWork.run(priority: .userInitiated) {
                    try BoundedFileReader.readPrefix(of: url, maxBytes: readLimit)
                }
                try Task.checkCancellation()
                do {
                    let root = try await BackgroundWork.run(priority: .userInitiated) {
                        format == .provisioningProfile
                            ? try StructuredDataNode.parseProvisioningProfile(data: readResult.data)
                            : try StructuredDataNode.parsePropertyList(data: readResult.data)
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
                        self.showRawFallback(text: prefix, appearanceMode: appearanceMode)
                    } else {
                        throw error
                    }
                }

            case .tsv, .psv, .dsv:
                let (readResult, table) = try await BackgroundWork.run(priority: .userInitiated) { () throws -> (BoundedFileReadResult, CSVTable) in
                    let readResult = try BoundedFileReader.readPrefix(of: url, maxBytes: limits.maxTextPreviewBytes)
                    try Task.checkCancellation()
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

        do {
            try await withTaskCancellationHandler {
                try await task.value
            } onCancel: {
                task.cancel()
            }
            activeTask = nil
        } catch {
            if generation == renderGeneration {
                activeTask = nil
            }
            throw error
        }
    }
}
