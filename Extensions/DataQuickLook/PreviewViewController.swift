//
//  PreviewViewController.swift
//  DataQuickLook
//

import Cocoa
import PreviewCore
import Quartz

@MainActor
final class PreviewViewController: NSViewController, QLPreviewingController {
    static let preferredSize = NSSize(width: 820, height: 560)

    private var activeView: NSView?
    private lazy var treeView = StructuredTreePreviewView()
    private lazy var tableView = TabularDataPreviewView()
    private lazy var sqliteView = SQLitePreviewView()
    private lazy var fallbackScrollView = NSScrollView()
    private lazy var fallbackTextView = FocusSafeTextView()

    override func loadView() {
        let container = NSView(frame: NSRect(origin: .zero, size: Self.preferredSize))
        view = container
        preferredContentSize = Self.preferredSize
    }

    override func viewDidDisappear() {
        super.viewDidDisappear()
        sqliteView.cancelPendingQueries()
    }

    private func showChildView(_ target: NSView) {
        guard activeView !== target else { return }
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

    private func showRawFallback(text: String, palette: ResolvedThemePalette) {
        fallbackTextView.isEditable = false
        fallbackTextView.isSelectable = true
        fallbackTextView.allowsUndo = false
        fallbackTextView.hasUserClickedInside = false
        fallbackTextView.backgroundColor = palette.background
        fallbackTextView.textColor = palette.text
        fallbackTextView.font = .monospacedSystemFont(ofSize: 12.5, weight: .regular)
        fallbackTextView.textContainerInset = NSSize(width: 12, height: 12)
        fallbackTextView.string = text

        fallbackScrollView.documentView = fallbackTextView
        fallbackScrollView.hasVerticalScroller = true
        fallbackScrollView.hasHorizontalScroller = true
        fallbackScrollView.autohidesScrollers = true
        fallbackScrollView.borderType = .noBorder
        fallbackScrollView.backgroundColor = palette.background

        showChildView(fallbackScrollView)
    }

    func preparePreviewOfFile(at url: URL) async throws {
        assert(QuickLookFirstResponderPolicy.claimsFirstResponderOnLoad == false)
        try IgnoredExtensionsSetting.guardNotIgnored(url: url, group: .data)

        guard let format = PreviewTargetClassifier.classifyData(url: url) else {
            throw CocoaError(.featureUnsupported)
        }

        loadViewIfNeeded()
        preferredContentSize = Self.preferredSize

        let limits = PreviewLimitsSetting.current
        let dataSettings = DataPreviewSettings.current
        let scheme = AppearanceMode.current.resolvedColorScheme(for: view.effectiveAppearance)
        let palette = ThemeColorsSetting.current.resolvedPalette(for: scheme)

        switch format {
        case .json:
            let readResult = try await BackgroundWork.run(priority: .userInitiated) {
                try BoundedFileReader.readPrefix(of: url, maxBytes: limits.maxTextPreviewBytes)
            }
            do {
                let root = try await BackgroundWork.run(priority: .userInitiated) {
                    try StructuredDataNode.parseJSON(data: readResult.data)
                }
                showChildView(treeView)
                treeView.display(
                    url: url,
                    format: format,
                    root: root,
                    readResult: readResult,
                    palette: palette,
                    defaultExpandDepth: dataSettings.jsonDefaultExpandDepth
                )
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                // If a multi-megabyte JSON file was truncated mid-object, show the bounded text cleanly.
                let prefix = BoundedFileReader.decodeUTF8Prefix(from: readResult.data, isTruncated: readResult.isTruncated)
                showRawFallback(text: prefix, palette: palette)
            }

        case .jsonLines:
            let (readResult, root) = try await BackgroundWork.run(priority: .userInitiated) { () throws -> (BoundedFileReadResult, StructuredDataNode) in
                let readResult = try BoundedFileReader.readPrefix(of: url, maxBytes: limits.maxTextPreviewBytes)
                let text = BoundedFileReader.decodeUTF8Prefix(from: readResult.data, isTruncated: readResult.isTruncated)
                let root = try StructuredDataNode.parseJSONLines(text: text, maxLines: limits.maxDataTableRows)
                return (readResult, root)
            }
            showChildView(treeView)
            treeView.display(
                url: url,
                format: format,
                root: root,
                readResult: readResult,
                palette: palette,
                defaultExpandDepth: dataSettings.jsonDefaultExpandDepth
            )

        case .plist:
            let plistLimit = max(limits.maxTextPreviewBytes, 4 * 1024 * 1024)
            let (readResult, root) = try await BackgroundWork.run(priority: .userInitiated) { () throws -> (BoundedFileReadResult, StructuredDataNode) in
                let readResult = try BoundedFileReader.readPrefix(of: url, maxBytes: plistLimit)
                let root = try StructuredDataNode.parsePropertyList(data: readResult.data)
                return (readResult, root)
            }
            showChildView(treeView)
            treeView.display(
                url: url,
                format: format,
                root: root,
                readResult: readResult,
                palette: palette,
                defaultExpandDepth: dataSettings.jsonDefaultExpandDepth
            )

        case .tsv:
            let (readResult, table) = try await BackgroundWork.run(priority: .userInitiated) { () throws -> (BoundedFileReadResult, CSVTable) in
                let readResult = try BoundedFileReader.readPrefix(of: url, maxBytes: limits.maxTextPreviewBytes)
                let text = BoundedFileReader.decodeUTF8Prefix(from: readResult.data, isTruncated: readResult.isTruncated)
                let table = CSVParser.parse(
                    text: text,
                    delimiter: "\t",
                    firstRowIsHeader: dataSettings.csvFirstRowIsHeader,
                    maxRows: limits.maxDataTableRows
                )
                return (readResult, table)
            }
            showChildView(tableView)
            tableView.display(
                url: url,
                format: format,
                table: table,
                readResult: readResult,
                palette: palette
            )

        case .sqlite:
            let maxSQLiteRows = limits.maxSQLitePreviewRows
            let (tables, initialQuery) = try await BackgroundWork.run(priority: .userInitiated) {
                try SQLiteReader.inspectDatabase(at: url, maxRows: maxSQLiteRows)
            }
            showChildView(sqliteView)
            sqliteView.display(
                url: url,
                tables: tables,
                initialQuery: initialQuery,
                maxRows: maxSQLiteRows,
                palette: palette
            )
        }
    }
}
