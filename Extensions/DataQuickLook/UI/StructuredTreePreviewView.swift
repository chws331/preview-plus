//
//  StructuredTreePreviewView.swift
//  DataQuickLook
//

import AppKit
import PreviewCore

@MainActor
final class StructuredTreePreviewView: NSView {
    private enum ColID {
        static let key = NSUserInterfaceItemIdentifier("StructuredCol.key")
        static let type = NSUserInterfaceItemIdentifier("StructuredCol.type")
        static let value = NSUserInterfaceItemIdentifier("StructuredCol.value")
    }

    private let headerBar = PreviewHeaderBarView()
    private let truncationBanner = TruncationBannerView()
    private var bannerHeightConstraint: NSLayoutConstraint!
    private let expandButton = NSButton()
    private let collapseButton = NSButton()

    private let scrollView = NSScrollView()
    private let outlineView = FocusSafeOutlineView()

    private var rootNode: StructuredDataNode?
    private var currentPalette: ResolvedThemePalette?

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

        truncationBanner.isHidden = true
        bannerHeightConstraint = truncationBanner.heightAnchor.constraint(equalToConstant: 0)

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
            bannerHeightConstraint,

            scrollView.topAnchor.constraint(equalTo: truncationBanner.bottomAnchor),
            scrollView.leadingAnchor.constraint(equalTo: leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])
    }

    func display(
        url: URL,
        format: PreviewDataFormat,
        root: StructuredDataNode,
        readResult: BoundedFileReadResult,
        palette: ResolvedThemePalette,
        defaultExpandDepth: Int
    ) {
        rootNode = root
        currentPalette = palette
        outlineView.hasUserClickedInside = false
        appearance = AppearanceMode.current.preferredNSAppearance

        let formatter = ByteCountFormatter()
        formatter.countStyle = .file
        let sizeText = formatter.string(fromByteCount: readResult.totalFileSize)
        headerBar.configure(
            badge: format.badgeTitle,
            title: url.lastPathComponent,
            subtitle: "\(root.displayValue) · \(sizeText)",
            palette: palette
        )

        layer?.backgroundColor = palette.background.cgColor
        headerBar.layer?.backgroundColor = palette.background.cgColor
        outlineView.backgroundColor = palette.background
        scrollView.backgroundColor = palette.background

        if readResult.isTruncated {
            truncationBanner.configure(displayedBytes: readResult.data.count, totalBytes: readResult.totalFileSize)
            truncationBanner.isHidden = false
            bannerHeightConstraint.isActive = false
        } else {
            truncationBanner.isHidden = true
            bannerHeightConstraint.isActive = true
        }

        outlineView.reloadData()
        expand(nodes: root.children, remainingDepth: max(0, defaultExpandDepth))
        assert(QuickLookFirstResponderPolicy.claimsFirstResponderOnLoad == false)
    }

    private func expand(nodes: [StructuredDataNode], remainingDepth: Int) {
        guard remainingDepth > 0 else { return }
        for node in nodes where node.isExpandable {
            outlineView.expandItem(node)
            if remainingDepth > 1 {
                expand(nodes: node.children, remainingDepth: remainingDepth - 1)
            }
        }
    }

    @objc private func expandAll(_ _: NSButton) {
        outlineView.expandItem(nil, expandChildren: true)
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
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        return pasteboard.setString(nodes.map(\.rawCopyString).joined(separator: "\n"), forType: .string)
    }

    @objc private func copyValuesAction(_ _: NSMenuItem) {
        let nodes = selectedOrClickedNodes()
        guard !nodes.isEmpty else { return }
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(nodes.map(\.rawCopyString).joined(separator: "\n"), forType: .string)
    }

    @objc private func copyKeyPathsAction(_ _: NSMenuItem) {
        let nodes = selectedOrClickedNodes()
        guard !nodes.isEmpty else { return }
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(nodes.map(\.keyPath).joined(separator: "\n"), forType: .string)
    }

    private func valueColor(for kind: StructuredValueKind) -> NSColor {
        let isDark = currentPalette?.colorScheme == .dark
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
        let cell: NSTableCellView
        let label: NSTextField

        if let reused = outlineView.makeView(withIdentifier: id, owner: nil) as? NSTableCellView,
           let existing = reused.textField {
            cell = reused
            label = existing
        } else {
            cell = NSTableCellView()
            cell.identifier = id
            label = NSTextField(labelWithString: "")
            label.translatesAutoresizingMaskIntoConstraints = false
            label.lineBreakMode = .byTruncatingTail
            cell.textField = label
            cell.addSubview(label)
            NSLayoutConstraint.activate([
                label.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 4),
                label.trailingAnchor.constraint(equalTo: cell.trailingAnchor, constant: -4),
                label.centerYAnchor.constraint(equalTo: cell.centerYAnchor),
            ])
        }

        switch id {
        case ColID.key:
            label.font = .monospacedSystemFont(ofSize: 12, weight: .medium)
            label.textColor = currentPalette?.link ?? .labelColor
            label.stringValue = node.key
        case ColID.type:
            label.font = .systemFont(ofSize: 11, weight: .regular)
            label.textColor = .secondaryLabelColor
            label.stringValue = node.kind.badgeLabel
        default:
            label.font = .monospacedSystemFont(ofSize: 12, weight: .regular)
            label.textColor = valueColor(for: node.kind)
            label.stringValue = node.displayValue
        }

        return cell
    }
}
