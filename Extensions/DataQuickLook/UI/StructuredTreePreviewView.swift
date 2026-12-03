//
//  StructuredTreePreviewView.swift
//  DataQuickLook
//
//  Expandable outline tree viewer for JSON, JSONL, Plist, and Provisioning Profiles.
//

import AppKit
import PreviewCore

@MainActor
final class StructuredTreePreviewView: NSView {
    private static let maxExpandedNodes = 2_000

    private enum ColID {
        static let key = NSUserInterfaceItemIdentifier("StructuredCol.key")
        static let type = NSUserInterfaceItemIdentifier("StructuredCol.type")
        static let value = NSUserInterfaceItemIdentifier("StructuredCol.value")
    }

    private let headerBar = PreviewHeaderBarView()
    private let truncationBanner = TruncationBannerView()
    private let expandButton = NSButton()
    private let collapseButton = NSButton()

    private let scrollView = NSScrollView()
    private let outlineView = FocusSafeOutlineView()

    private var rootNode: StructuredDataNode?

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

        expandButton.translatesAutoresizingMaskIntoConstraints = false
        expandButton.bezelStyle = .accessoryBarAction
        expandButton.title = PreviewPreferencesStore.localizedCore("Expand All", comment: "Expand JSON tree")
        expandButton.font = .systemFont(ofSize: 11, weight: .medium)
        expandButton.target = self
        expandButton.action = #selector(expandAll(_:))

        collapseButton.translatesAutoresizingMaskIntoConstraints = false
        collapseButton.bezelStyle = .accessoryBarAction
        collapseButton.title = PreviewPreferencesStore.localizedCore("Collapse", comment: "Collapse JSON tree")
        collapseButton.font = .systemFont(ofSize: 11, weight: .medium)
        collapseButton.target = self
        collapseButton.action = #selector(collapseAll(_:))

        headerBar.trailingStack.addArrangedSubview(expandButton)
        headerBar.trailingStack.addArrangedSubview(collapseButton)

        let keyCol = NSTableColumn(identifier: ColID.key)
        keyCol.title = PreviewPreferencesStore.localizedCore("Key", comment: "Structured key column")
        keyCol.width = 220
        keyCol.minWidth = 120
        keyCol.resizingMask = [.userResizingMask, .autoresizingMask]

        let typeCol = NSTableColumn(identifier: ColID.type)
        typeCol.title = PreviewPreferencesStore.localizedCore("Type", comment: "Structured type column")
        typeCol.width = 86
        typeCol.minWidth = 64
        typeCol.resizingMask = .userResizingMask

        let valueCol = NSTableColumn(identifier: ColID.value)
        valueCol.title = PreviewPreferencesStore.localizedCore("Value", comment: "Structured value column")
        valueCol.width = 430
        valueCol.minWidth = 140
        valueCol.resizingMask = [.userResizingMask, .autoresizingMask]

        outlineView.addTableColumn(keyCol)
        outlineView.addTableColumn(typeCol)
        outlineView.addTableColumn(valueCol)
        outlineView.outlineTableColumn = keyCol
        outlineView.headerView = NSTableHeaderView()
        outlineView.usesAlternatingRowBackgroundColors = true
        outlineView.rowHeight = 23
        outlineView.columnAutoresizingStyle = .lastColumnOnlyAutoresizingStyle
        outlineView.allowsMultipleSelection = true
        outlineView.delegate = self
        outlineView.dataSource = self
        outlineView.menu = makeContextMenu()
        outlineView.onCopyShortcut = { [weak self] in
            self?.copySelectedValues() ?? false
        }

        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.documentView = outlineView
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
        let visibleRows = outlineView.rows(in: outlineView.visibleRect)
        if visibleRows.length > 0 {
            outlineView.reloadData(
                forRowIndexes: IndexSet(integersIn: visibleRows.location..<NSMaxRange(visibleRows)),
                columnIndexes: IndexSet(integersIn: 0..<outlineView.numberOfColumns)
            )
        }
    }

    private func updateNativeSurfaceColors() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            layer?.backgroundColor = NSColor.textBackgroundColor.cgColor
            headerBar.layer?.backgroundColor = NSColor.windowBackgroundColor.cgColor
        }
        outlineView.backgroundColor = .textBackgroundColor
        scrollView.backgroundColor = .textBackgroundColor
    }

    func display(
        url: URL,
        format: PreviewDataFormat,
        root: StructuredDataNode,
        readResult: BoundedFileReadResult,
        appearanceMode: AppearanceMode,
        defaultExpandDepth: Int,
        isRowTruncated: Bool = false
    ) {
        rootNode = root
        outlineView.hasUserClickedInside = false
        appearance = appearanceMode.preferredNSAppearance

        let sizeText = PreviewFormatting.fileByteFormatter.string(fromByteCount: readResult.totalFileSize)
        headerBar.configure(
            badge: format.badgeTitle,
            title: url.lastPathComponent,
            subtitle: "\(root.displayValue) · \(sizeText)"
        )
        updateNativeSurfaceColors()

        if readResult.isTruncated {
            truncationBanner.configure(displayedBytes: readResult.data.count, totalBytes: readResult.totalFileSize)
            truncationBanner.setBannerVisible(true)
        } else if isRowTruncated {
            truncationBanner.configure(
                customMessage: String.localizedStringWithFormat(
                    PreviewPreferencesStore.localizedCore("Showing the first %d rows", comment: "Row limit banner"),
                    root.childCount
                )
            )
            truncationBanner.setBannerVisible(true)
        } else {
            truncationBanner.setBannerVisible(false)
        }

        outlineView.reloadData()
        var budget = Self.maxExpandedNodes
        outlineView.beginUpdates()
        expand(nodes: root.children, remainingDepth: max(0, defaultExpandDepth), budget: &budget)
        outlineView.endUpdates()
        scrollView.contentView.scroll(to: .zero)
        scrollView.reflectScrolledClipView(scrollView.contentView)
        assert(QuickLookFirstResponderPolicy.claimsFirstResponderOnLoad == false)
    }

    private func expand(nodes: [StructuredDataNode], remainingDepth: Int, budget: inout Int) {
        guard remainingDepth > 0, budget > 0 else { return }
        for node in nodes where node.isExpandable {
            guard budget > 0 else { break }
            budget -= 1
            outlineView.expandItem(node)
            if remainingDepth > 1 {
                expand(nodes: node.children, remainingDepth: remainingDepth - 1, budget: &budget)
            }
        }
    }

    @objc private func expandAll(_ _: NSButton) {
        guard let rootNode else { return }
        var budget = Self.maxExpandedNodes
        let topNodes = rootNode.isExpandable ? rootNode.children : [rootNode]
        outlineView.beginUpdates()
        expand(nodes: topNodes, remainingDepth: Int.max, budget: &budget)
        outlineView.endUpdates()
    }

    @objc private func collapseAll(_ _: NSButton) {
        outlineView.collapseItem(nil, collapseChildren: true)
    }

    private func makeContextMenu() -> NSMenu {
        let menu = NSMenu()
        menu.delegate = self
        return menu
    }

    private func selectedOrClickedNodes() -> [StructuredDataNode] {
        let clicked = outlineView.clickedRow
        let selected = outlineView.selectedRowIndexes
        if clicked >= 0 {
            if selected.contains(clicked) {
                return selected.compactMap { outlineView.item(atRow: $0) as? StructuredDataNode }
            }
            if let single = outlineView.item(atRow: clicked) as? StructuredDataNode {
                return [single]
            }
        }
        return selected.compactMap { outlineView.item(atRow: $0) as? StructuredDataNode }
    }

    @discardableResult
    private func copySelectedValues() -> Bool {
        let nodes = outlineView.selectedRowIndexes.compactMap {
            outlineView.item(atRow: $0) as? StructuredDataNode
        }
        guard !nodes.isEmpty else { return false }
        return PreviewPasteboard.copy(nodes.map(\.rawCopyString).joined(separator: "\n"), beepOnFailure: false)
    }

    @objc private func copyValuesAction(_ _: NSMenuItem) {
        let nodes = selectedOrClickedNodes()
        guard !nodes.isEmpty else { return }
        PreviewPasteboard.copy(nodes.map(\.rawCopyString).joined(separator: "\n"), beepOnFailure: false)
    }

    @objc private func copyKeyPathsAction(_ _: NSMenuItem) {
        let nodes = selectedOrClickedNodes()
        guard !nodes.isEmpty else { return }
        PreviewPasteboard.copy(nodes.map(\.keyPath).joined(separator: "\n"), beepOnFailure: false)
    }

    private func valueColor(for kind: StructuredValueKind) -> NSColor {
        let isDark = effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        switch kind {
        case .string:
            return isDark
                ? NSColor(srgbRed: 0.99, green: 0.56, blue: 0.44, alpha: 1)
                : NSColor(srgbRed: 0.77, green: 0.10, blue: 0.09, alpha: 1)
        case .number:
            return isDark
                ? NSColor(srgbRed: 0.82, green: 0.74, blue: 0.98, alpha: 1)
                : NSColor(srgbRed: 0.11, green: 0.00, blue: 0.81, alpha: 1)
        case .boolean:
            return isDark
                ? NSColor(srgbRed: 0.99, green: 0.42, blue: 0.65, alpha: 1)
                : NSColor(srgbRed: 0.68, green: 0.11, blue: 0.49, alpha: 1)
        case .null:
            return .tertiaryLabelColor
        case .object, .array, .date, .data:
            return .secondaryLabelColor
        }
    }
}

extension StructuredTreePreviewView: NSMenuDelegate {
    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        guard !selectedOrClickedNodes().isEmpty else { return }

        let copyValue = NSMenuItem(
            title: PreviewPreferencesStore.localizedCore("Copy Value", comment: "Copy structured value"),
            action: #selector(copyValuesAction(_:)),
            keyEquivalent: ""
        )
        copyValue.target = self
        menu.addItem(copyValue)

        let copyPath = NSMenuItem(
            title: PreviewPreferencesStore.localizedCore("Copy Key Path", comment: "Copy JSON key path"),
            action: #selector(copyKeyPathsAction(_:)),
            keyEquivalent: ""
        )
        copyPath.target = self
        menu.addItem(copyPath)
    }
}

extension StructuredTreePreviewView: NSOutlineViewDataSource, NSOutlineViewDelegate {
    func outlineView(_ outlineView: NSOutlineView, numberOfChildrenOfItem item: Any?) -> Int {
        guard let rootNode else { return 0 }
        guard let node = item as? StructuredDataNode else {
            return rootNode.isExpandable ? rootNode.children.count : 1
        }
        return node.children.count
    }

    func outlineView(_ outlineView: NSOutlineView, child index: Int, ofItem item: Any?) -> Any {
        guard let node = item as? StructuredDataNode else {
            if let rootNode, rootNode.isExpandable {
                return rootNode.children[index]
            }
            return rootNode as Any
        }
        return node.children[index]
    }

    func outlineView(_ outlineView: NSOutlineView, isItemExpandable item: Any) -> Bool {
        (item as? StructuredDataNode)?.isExpandable ?? false
    }

    func outlineView(_ outlineView: NSOutlineView, viewFor tableColumn: NSTableColumn?, item: Any) -> NSView? {
        guard let tableColumn, let node = item as? StructuredDataNode else { return nil }
        let id = tableColumn.identifier

        let text: String
        let font: NSFont
        let textColor: NSColor

        switch id {
        case ColID.key:
            text = node.key
            font = .monospacedSystemFont(ofSize: 12, weight: .medium)
            textColor = .linkColor
        case ColID.type:
            text = node.kind.badgeLabel
            font = .systemFont(ofSize: 11, weight: .regular)
            textColor = .secondaryLabelColor
        default:
            text = node.displayValue
            font = .monospacedSystemFont(ofSize: 12, weight: .regular)
            textColor = valueColor(for: node.kind)
        }

        return PreviewTableCellFactory.makeTextCell(
            identifier: id,
            in: outlineView,
            text: text,
            font: font,
            textColor: textColor
        )
    }
}
