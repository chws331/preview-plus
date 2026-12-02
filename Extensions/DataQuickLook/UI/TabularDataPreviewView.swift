//
//  TabularDataPreviewView.swift
//  DataQuickLook
//

import AppKit
import PreviewCore

@MainActor
final class TabularDataPreviewView: NSView {
    private static let byteFormatter: ByteCountFormatter = {
        let formatter = ByteCountFormatter()
        formatter.countStyle = .file
        return formatter
    }()

    private let headerBar = PreviewHeaderBarView()
    private let truncationBanner = TruncationBannerView()
    private var bannerHeightConstraint: NSLayoutConstraint!

    private let scrollView = NSScrollView()
    private let tableView = FocusSafeTableView()

    private var headers: [String] = []
    private var rows: [[String]] = []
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

        truncationBanner.isHidden = true
        bannerHeightConstraint = truncationBanner.heightAnchor.constraint(equalToConstant: 0)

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
        table: CSVTable,
        readResult: BoundedFileReadResult,
        palette: ResolvedThemePalette
    ) {
        headers = table.headers
        rows = table.rows
        currentPalette = palette
        tableView.hasUserClickedInside = false
        appearance = AppearanceMode.current.preferredNSAppearance

        let sizeText = Self.byteFormatter.string(fromByteCount: readResult.totalFileSize)
        let dimsText = String.localizedStringWithFormat(
            PreviewPreferencesStore.localizedCore("%d rows × %d cols", comment: "CSV dimensions"),
            table.rows.count,
            table.columnCount
        )
        headerBar.configure(
            badge: format.badgeTitle,
            title: url.lastPathComponent,
            subtitle: "\(dimsText) · \(sizeText)",
            palette: palette
        )

        layer?.backgroundColor = palette.background.cgColor
        headerBar.layer?.backgroundColor = palette.background.cgColor
        tableView.backgroundColor = palette.background
        scrollView.backgroundColor = palette.background

        if readResult.isTruncated || table.isTruncated {
            if readResult.isTruncated {
                truncationBanner.configure(displayedBytes: readResult.data.count, totalBytes: readResult.totalFileSize)
            } else {
                truncationBanner.configure(
                    customMessage: String(
                        format: PreviewPreferencesStore.localizedCore("Showing the first %d rows", comment: "Row limit banner"),
                        table.rows.count
                    )
                )
            }
            truncationBanner.isHidden = false
            bannerHeightConstraint.isActive = false
        } else {
            truncationBanner.isHidden = true
            bannerHeightConstraint.isActive = true
        }

        rebuildColumns()
        tableView.reloadData()
        assert(QuickLookFirstResponderPolicy.claimsFirstResponderOnLoad == false)
    }

    private func rebuildColumns() {
        for column in tableView.tableColumns {
            tableView.removeTableColumn(column)
        }

        let rowNumColumn = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("CSV.RowNum"))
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
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        return pasteboard.setString(lines.joined(separator: "\n"), forType: .string)
    }

    @objc private func copyCellAction(_ _: NSMenuItem) {
        let row = tableView.clickedRow
        let col = tableView.clickedColumn
        guard row >= 0, rows.indices.contains(row),
              col >= 0, tableView.tableColumns.indices.contains(col) else { return }
        let colID = tableView.tableColumns[col].identifier.rawValue
        guard colID != "CSV.RowNum",
              colID.hasPrefix("CSV.Col."),
              let dataCol = Int(colID.dropFirst("CSV.Col.".count)),
              rows[row].indices.contains(dataCol) else { return }
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(rows[row][dataCol], forType: .string)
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
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(lines.joined(separator: "\n"), forType: .string)
    }
}

extension TabularDataPreviewView: NSMenuDelegate {
    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let row = tableView.clickedRow
        guard row >= 0 || !tableView.selectedRowIndexes.isEmpty else { return }

        if row >= 0 && tableView.clickedColumn >= 1 {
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
        let cell: NSTableCellView
        let label: NSTextField

        if let reused = tableView.makeView(withIdentifier: id, owner: nil) as? NSTableCellView,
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
                label.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 6),
                label.trailingAnchor.constraint(equalTo: cell.trailingAnchor, constant: -6),
                label.centerYAnchor.constraint(equalTo: cell.centerYAnchor),
            ])
        }

        if id.rawValue == "CSV.RowNum" {
            label.font = .monospacedDigitSystemFont(ofSize: 11, weight: .regular)
            label.alignment = .right
            label.textColor = .tertiaryLabelColor
            label.stringValue = "\(row + 1)"
            return cell
        }

        let colIndex = Int(id.rawValue.replacingOccurrences(of: "CSV.Col.", with: "")) ?? 0
        let value = rows[row].indices.contains(colIndex) ? rows[row][colIndex] : ""
        label.font = .monospacedDigitSystemFont(ofSize: 12, weight: .regular)
        label.alignment = .left
        label.textColor = currentPalette?.text ?? .labelColor
        label.stringValue = value
        return cell
    }
}
