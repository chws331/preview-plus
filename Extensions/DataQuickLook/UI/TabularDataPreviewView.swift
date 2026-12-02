//
//  TabularDataPreviewView.swift
//  DataQuickLook
//
//  Sortable grid viewer for TSV, TAB, PSV, and DSV delimited tables.
//

import AppKit
import PreviewCore

@MainActor
final class TabularDataPreviewView: NSView {
    private static let rowNumColumnID = NSUserInterfaceItemIdentifier("CSV.RowNum")

    private let headerBar = PreviewHeaderBarView()
    private let truncationBanner = TruncationBannerView()

    private let scrollView = NSScrollView()
    private let tableView = FocusSafeTableView()

    private var headers: [String] = []
    private var rows: [[String]] = []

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

        tableView.headerView = NSTableHeaderView()
        tableView.usesAlternatingRowBackgroundColors = true
        tableView.gridStyleMask = [.solidVerticalGridLineMask, .solidHorizontalGridLineMask]
        tableView.rowHeight = 23
        tableView.allowsMultipleSelection = true
        tableView.allowsColumnResizing = true
        tableView.allowsColumnReordering = true
        tableView.columnAutoresizingStyle = .noColumnAutoresizing
        tableView.delegate = self
        tableView.dataSource = self
        tableView.menu = makeContextMenu()
        tableView.onCopyShortcut = { [weak self] in
            self?.copySelectedRows() ?? false
        }

        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.documentView = tableView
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

    private func updateNativeSurfaceColors() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            layer?.backgroundColor = NSColor.textBackgroundColor.cgColor
            headerBar.layer?.backgroundColor = NSColor.windowBackgroundColor.cgColor
        }
        tableView.backgroundColor = .textBackgroundColor
        scrollView.backgroundColor = .textBackgroundColor
    }

    func display(
        url: URL,
        format: PreviewDataFormat,
        table: CSVTable,
        readResult: BoundedFileReadResult,
        appearanceMode: AppearanceMode
    ) {
        headers = table.headers
        rows = table.rows
        tableView.hasUserClickedInside = false
        tableView.sortDescriptors = []
        appearance = appearanceMode.preferredNSAppearance

        let sizeText = PreviewFormatting.fileByteFormatter.string(fromByteCount: readResult.totalFileSize)
        let dimsText = String.localizedStringWithFormat(
            PreviewPreferencesStore.localizedCore("%d rows × %d cols", comment: "CSV dimensions"),
            table.rows.count,
            table.columnCount
        )
        headerBar.configure(
            badge: format.badgeTitle,
            title: url.lastPathComponent,
            subtitle: "\(dimsText) · \(sizeText)"
        )
        updateNativeSurfaceColors()

        if readResult.isTruncated {
            truncationBanner.configure(displayedBytes: readResult.data.count, totalBytes: readResult.totalFileSize)
            truncationBanner.setBannerVisible(true)
        } else if table.rowsTruncated {
            truncationBanner.configure(
                customMessage: String.localizedStringWithFormat(
                    PreviewPreferencesStore.localizedCore("Showing the first %d rows", comment: "Row limit banner"),
                    table.rows.count
                )
            )
            truncationBanner.setBannerVisible(true)
        } else if table.columnsTruncated {
            truncationBanner.configure(
                customMessage: String.localizedStringWithFormat(
                    PreviewPreferencesStore.localizedCore("Showing the first %d columns", comment: "Column limit banner"),
                    table.columnCount
                )
            )
            truncationBanner.setBannerVisible(true)
        } else {
            truncationBanner.setBannerVisible(false)
        }

        rebuildColumns()
        tableView.reloadData()
        scrollView.contentView.scroll(to: .zero)
        scrollView.reflectScrolledClipView(scrollView.contentView)
        assert(QuickLookFirstResponderPolicy.claimsFirstResponderOnLoad == false)
    }

    private func rebuildColumns() {
        for column in tableView.tableColumns {
            tableView.removeTableColumn(column)
        }

        let rowNumColumn = NSTableColumn(identifier: Self.rowNumColumnID)
        rowNumColumn.title = "#"
        rowNumColumn.width = 48
        rowNumColumn.minWidth = 36
        rowNumColumn.resizingMask = .userResizingMask
        rowNumColumn.headerCell.alignment = .right
        tableView.addTableColumn(rowNumColumn)

        for (index, title) in headers.enumerated() {
            let col = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("CSV.Col.\(index)"))
            col.title = title
            col.width = 140
            col.minWidth = 60
            col.resizingMask = .userResizingMask
            col.sortDescriptorPrototype = NSSortDescriptor(key: "\(index)", ascending: true)
            tableView.addTableColumn(col)
        }
    }

    private func makeContextMenu() -> NSMenu {
        let menu = NSMenu()
        menu.delegate = self
        return menu
    }

    @discardableResult
    private func copySelectedRows() -> Bool {
        let selected = tableView.selectedRowIndexes
        guard !selected.isEmpty else { return false }
        let lines = selected.compactMap { rowIdx -> String? in
            guard rows.indices.contains(rowIdx) else { return nil }
            return rows[rowIdx].joined(separator: "\t")
        }
        guard !lines.isEmpty else { return false }
        return PreviewPasteboard.copy(lines.joined(separator: "\n"), beepOnFailure: false)
    }

    @objc private func copyCellAction(_ _: NSMenuItem) {
        let row = tableView.clickedRow
        let col = tableView.clickedColumn
        guard row >= 0, rows.indices.contains(row),
              col >= 0, tableView.tableColumns.indices.contains(col) else { return }
        let colID = tableView.tableColumns[col].identifier
        guard colID != Self.rowNumColumnID,
              colID.rawValue.hasPrefix("CSV.Col."),
              let dataCol = Int(colID.rawValue.dropFirst("CSV.Col.".count)),
              rows[row].indices.contains(dataCol) else { return }
        PreviewPasteboard.copy(rows[row][dataCol], beepOnFailure: false)
    }

    @objc private func copyRowAction(_ _: NSMenuItem) {
        let row = tableView.clickedRow
        let indices = row >= 0 && !tableView.selectedRowIndexes.contains(row)
            ? IndexSet(integer: row)
            : tableView.selectedRowIndexes
        let lines = indices.compactMap { idx -> String? in
            guard rows.indices.contains(idx) else { return nil }
            return rows[idx].joined(separator: "\t")
        }
        guard !lines.isEmpty else { return }
        PreviewPasteboard.copy(lines.joined(separator: "\n"), beepOnFailure: false)
    }
}

extension TabularDataPreviewView: NSMenuDelegate {
    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let row = tableView.clickedRow
        let col = tableView.clickedColumn
        guard row >= 0 || !tableView.selectedRowIndexes.isEmpty else { return }

        if row >= 0,
           col >= 0,
           tableView.tableColumns.indices.contains(col),
           tableView.tableColumns[col].identifier != Self.rowNumColumnID {
            let cellItem = NSMenuItem(
                title: PreviewPreferencesStore.localizedCore("Copy Cell", comment: "Copy table cell"),
                action: #selector(copyCellAction(_:)),
                keyEquivalent: ""
            )
            cellItem.target = self
            menu.addItem(cellItem)
        }

        let rowItem = NSMenuItem(
            title: PreviewPreferencesStore.localizedCore("Copy Row (TSV)", comment: "Copy table row"),
            action: #selector(copyRowAction(_:)),
            keyEquivalent: ""
        )
        rowItem.target = self
        menu.addItem(rowItem)
    }
}

extension TabularDataPreviewView: NSTableViewDataSource, NSTableViewDelegate {
    func numberOfRows(in tableView: NSTableView) -> Int {
        rows.count
    }

    func tableView(_ tableView: NSTableView, sortDescriptorsDidChange oldDescriptors: [NSSortDescriptor]) {
        guard let descriptor = tableView.sortDescriptors.first,
              let key = descriptor.key,
              let colIndex = Int(key) else { return }
        let ascending = descriptor.ascending

        enum SortKey {
            case finiteNumber(Double, String)
            case text(String)
        }

        func makeKey(for row: [String]) -> SortKey {
            let value = row.indices.contains(colIndex) ? row[colIndex] : ""
            if let num = Double(value), num.isFinite {
                return .finiteNumber(num, value)
            }
            return .text(value)
        }

        func lessThan(_ lhs: SortKey, _ rhs: SortKey) -> Bool {
            switch (lhs, rhs) {
            case (.finiteNumber(let ln, let ls), .finiteNumber(let rn, let rs)):
                if ln != rn { return ln < rn }
                return ls < rs
            case (.finiteNumber, .text):
                return true
            case (.text, .finiteNumber):
                return false
            case (.text(let ls), .text(let rs)):
                let cmp = ls.localizedStandardCompare(rs)
                if cmp != .orderedSame { return cmp == .orderedAscending }
                return ls < rs
            }
        }

        let decorated = rows.map { ($0, makeKey(for: $0)) }
        let sorted = decorated.sorted { lhs, rhs in
            ascending ? lessThan(lhs.1, rhs.1) : lessThan(rhs.1, lhs.1)
        }
        rows = sorted.map(\.0)
        tableView.reloadData()
    }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        guard let tableColumn, rows.indices.contains(row) else { return nil }
        let id = tableColumn.identifier

        if id == Self.rowNumColumnID {
            return PreviewTableCellFactory.makeTextCell(
                identifier: id,
                in: tableView,
                text: "\(row + 1)",
                font: .monospacedDigitSystemFont(ofSize: 11, weight: .regular),
                textColor: .tertiaryLabelColor,
                alignment: .right,
                horizontalPadding: 6
            )
        }

        let colIndex = Int(id.rawValue.replacingOccurrences(of: "CSV.Col.", with: "")) ?? 0
        let value = rows[row].indices.contains(colIndex) ? rows[row][colIndex] : ""
        return PreviewTableCellFactory.makeTextCell(
            identifier: id,
            in: tableView,
            text: value,
            font: .monospacedDigitSystemFont(ofSize: 12, weight: .regular),
            textColor: .labelColor,
            alignment: .left,
            horizontalPadding: 6
        )
    }
}
