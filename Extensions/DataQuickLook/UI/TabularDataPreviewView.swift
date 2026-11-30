//
//  TabularDataPreviewView.swift
//  DataQuickLook
//

import AppKit
import PreviewCore

@MainActor
final class TabularDataPreviewView: NSView {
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

        let formatter = ByteCountFormatter()
        formatter.countStyle = .file
        let sizeText = formatter.string(fromByteCount: readResult.totalFileSize)
        let dimsText = String.localizedStringWithFormat(
            NSLocalizedString("%d rows × %d cols", comment: "CSV dimensions"),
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
                        format: NSLocalizedString("Showing the first %d rows", comment: "Row limit banner"),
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
        guard row >= 0, rows.indices.contains(row), col >= 1 else { return }
        let dataCol = col - 1
        guard rows[row].indices.contains(dataCol) else { return }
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
                title: NSLocalizedString("Copy Cell", comment: "Copy table cell"),
                action: #selector(copyCellAction(_:)),
                keyEquivalent: ""
            )
            cellItem.target = self
            menu.addItem(cellItem)
        }

        let rowItem = NSMenuItem(
            title: NSLocalizedString("Copy Row (TSV)", comment: "Copy table row"),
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
        rows.sort { lhs, rhs in
            let lVal = lhs.indices.contains(colIndex) ? lhs[colIndex] : ""
            let rVal = rhs.indices.contains(colIndex) ? rhs[colIndex] : ""
            if let lNum = Double(lVal), let rNum = Double(rVal), lNum != rNum {
                return ascending ? (lNum < rNum) : (lNum > rNum)
            }
            let cmp = lVal.localizedStandardCompare(rVal)
            if cmp == .orderedSame { return false }
            return ascending ? (cmp == .orderedAscending) : (cmp == .orderedDescending)
        }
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
