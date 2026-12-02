//
//  SQLitePreviewView.swift
//  DataQuickLook
//

import AppKit
import PreviewCore

@MainActor
final class SQLitePreviewView: NSView {
    private static let byteFormatter: ByteCountFormatter = {
        let formatter = ByteCountFormatter()
        formatter.countStyle = .file
        return formatter
    }()

    private let headerBar = PreviewHeaderBarView()
    private let splitView = NSSplitView()

    private let tablesScrollView = NSScrollView()
    private let tablesListView = FocusSafeTableView()

    private let rightPane = NSView()
    private let schemaContainer = NSView()
    private let schemaLabel = NSTextField(labelWithString: "")
    private let truncationBanner = TruncationBannerView()
    private var bannerHeightConstraint: NSLayoutConstraint!
    private let rowsScrollView = NSScrollView()
    private let rowsTableView = FocusSafeTableView()

    private var databaseURL: URL?
    private var tables: [SQLiteTableInfo] = []
    private var currentQuery: SQLiteQueryResult?
    private var maxRows = 500
    private var currentPalette: ResolvedThemePalette?
    private var queryTask: Task<Void, Never>?
    private var isApplyingProgrammaticSelection = false

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setupHierarchy()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        queryTask?.cancel()
    }

    private func setupHierarchy() {
        wantsLayer = true

        splitView.translatesAutoresizingMaskIntoConstraints = false
        splitView.isVertical = true
        splitView.dividerStyle = .thin

        // Left: Table list
        let tableCol = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("SQLite.TableName"))
        tableCol.title = PreviewPreferencesStore.localizedCore("Tables", comment: "SQLite tables column")
        tableCol.width = 165
        tableCol.minWidth = 120
        tablesListView.addTableColumn(tableCol)
        tablesListView.headerView = NSTableHeaderView()
        tablesListView.rowHeight = 24
        tablesListView.delegate = self
        tablesListView.dataSource = self

        tablesScrollView.documentView = tablesListView
        tablesScrollView.hasVerticalScroller = true
        tablesScrollView.autohidesScrollers = true
        tablesScrollView.borderType = .noBorder

        // Right: Schema + Truncation banner + Rows grid
        schemaContainer.translatesAutoresizingMaskIntoConstraints = false
        schemaContainer.wantsLayer = true

        schemaLabel.translatesAutoresizingMaskIntoConstraints = false
        schemaLabel.font = .monospacedSystemFont(ofSize: 11, weight: .regular)
        schemaLabel.textColor = .secondaryLabelColor
        schemaLabel.lineBreakMode = .byTruncatingTail
        schemaLabel.isSelectable = false

        let schemaSep = NSBox()
        schemaSep.translatesAutoresizingMaskIntoConstraints = false
        schemaSep.boxType = .separator

        schemaContainer.addSubview(schemaLabel)
        schemaContainer.addSubview(schemaSep)

        truncationBanner.isHidden = true
        bannerHeightConstraint = truncationBanner.heightAnchor.constraint(equalToConstant: 0)

        rowsTableView.headerView = NSTableHeaderView()
        rowsTableView.usesAlternatingRowBackgroundColors = true
        rowsTableView.gridStyleMask = [.solidVerticalGridLineMask, .solidHorizontalGridLineMask]
        rowsTableView.rowHeight = 23
        rowsTableView.allowsMultipleSelection = true
        rowsTableView.columnAutoresizingStyle = .noColumnAutoresizing
        rowsTableView.delegate = self
        rowsTableView.dataSource = self
        rowsTableView.onCopyShortcut = { [weak self] in
            self?.copySelectedRows() ?? false
        }

        rowsScrollView.translatesAutoresizingMaskIntoConstraints = false
        rowsScrollView.documentView = rowsTableView
        rowsScrollView.hasVerticalScroller = true
        rowsScrollView.hasHorizontalScroller = true
        rowsScrollView.autohidesScrollers = true
        rowsScrollView.borderType = .noBorder

        rightPane.addSubview(schemaContainer)
        rightPane.addSubview(truncationBanner)
        rightPane.addSubview(rowsScrollView)

        NSLayoutConstraint.activate([
            schemaContainer.topAnchor.constraint(equalTo: rightPane.topAnchor),
            schemaContainer.leadingAnchor.constraint(equalTo: rightPane.leadingAnchor),
            schemaContainer.trailingAnchor.constraint(equalTo: rightPane.trailingAnchor),
            schemaContainer.heightAnchor.constraint(equalToConstant: 28),

            schemaLabel.leadingAnchor.constraint(equalTo: schemaContainer.leadingAnchor, constant: 10),
            schemaLabel.trailingAnchor.constraint(equalTo: schemaContainer.trailingAnchor, constant: -10),
            schemaLabel.centerYAnchor.constraint(equalTo: schemaContainer.centerYAnchor),

            schemaSep.leadingAnchor.constraint(equalTo: schemaContainer.leadingAnchor),
            schemaSep.trailingAnchor.constraint(equalTo: schemaContainer.trailingAnchor),
            schemaSep.bottomAnchor.constraint(equalTo: schemaContainer.bottomAnchor),

            truncationBanner.topAnchor.constraint(equalTo: schemaContainer.bottomAnchor),
            truncationBanner.leadingAnchor.constraint(equalTo: rightPane.leadingAnchor),
            truncationBanner.trailingAnchor.constraint(equalTo: rightPane.trailingAnchor),
            bannerHeightConstraint,

            rowsScrollView.topAnchor.constraint(equalTo: truncationBanner.bottomAnchor),
            rowsScrollView.leadingAnchor.constraint(equalTo: rightPane.leadingAnchor),
            rowsScrollView.trailingAnchor.constraint(equalTo: rightPane.trailingAnchor),
            rowsScrollView.bottomAnchor.constraint(equalTo: rightPane.bottomAnchor),
        ])

        splitView.addArrangedSubview(tablesScrollView)
        splitView.addArrangedSubview(rightPane)

        addSubview(headerBar)
        addSubview(splitView)

        NSLayoutConstraint.activate([
            headerBar.topAnchor.constraint(equalTo: topAnchor),
            headerBar.leadingAnchor.constraint(equalTo: leadingAnchor),
            headerBar.trailingAnchor.constraint(equalTo: trailingAnchor),

            splitView.topAnchor.constraint(equalTo: headerBar.bottomAnchor),
            splitView.leadingAnchor.constraint(equalTo: leadingAnchor),
            splitView.trailingAnchor.constraint(equalTo: trailingAnchor),
            splitView.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])
    }

    func display(
        url: URL,
        tables: [SQLiteTableInfo],
        initialQuery: SQLiteQueryResult?,
        maxRows: Int,
        palette: ResolvedThemePalette
    ) {
        queryTask?.cancel()
        databaseURL = url
        self.tables = tables
        self.maxRows = maxRows
        self.currentPalette = palette
        tablesListView.hasUserClickedInside = false
        rowsTableView.hasUserClickedInside = false
        appearance = AppearanceMode.current.preferredNSAppearance

        let fileSize = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize).map(Int64.init) ?? 0
        let sizeText = Self.byteFormatter.string(fromByteCount: fileSize)
        let tableCountText = String.localizedStringWithFormat(
            PreviewPreferencesStore.localizedCore("%d tables", comment: "SQLite table count"),
            tables.count
        )

        headerBar.configure(
            badge: "SQLITE",
            title: url.lastPathComponent,
            subtitle: "\(tableCountText) · \(sizeText)",
            palette: palette
        )

        layer?.backgroundColor = palette.background.cgColor
        headerBar.layer?.backgroundColor = palette.background.cgColor
        schemaContainer.layer?.backgroundColor = palette.codeBackground.cgColor
        tablesListView.backgroundColor = palette.background
        rowsTableView.backgroundColor = palette.background

        tablesListView.reloadData()
        if !tables.isEmpty {
            isApplyingProgrammaticSelection = true
            tablesListView.selectRowIndexes(IndexSet(integer: 0), byExtendingSelection: false)
            isApplyingProgrammaticSelection = false
            applyQueryResult(initialQuery, for: tables[0])
        } else {
            schemaLabel.stringValue = PreviewPreferencesStore.localizedCore("No user tables found", comment: "Empty SQLite DB")
            applyQueryResult(nil, for: nil)
        }
        splitView.setPosition(185, ofDividerAt: 0)
        assert(QuickLookFirstResponderPolicy.claimsFirstResponderOnLoad == false)
    }

    private func applyQueryResult(_ result: SQLiteQueryResult?, for table: SQLiteTableInfo?) {
        currentQuery = result
        if let table {
            let collapsedSQL = (table.sql ?? "").replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            schemaLabel.stringValue = collapsedSQL.isEmpty ? table.name : collapsedSQL
            schemaLabel.toolTip = table.sql
        }

        if let result, result.isTruncated {
            truncationBanner.configure(
                customMessage: String(
                    format: PreviewPreferencesStore.localizedCore("Showing the first %d rows", comment: "Row limit banner"),
                    result.rows.count
                )
            )
            truncationBanner.isHidden = false
            bannerHeightConstraint.isActive = false
        } else {
            truncationBanner.isHidden = true
            bannerHeightConstraint.isActive = true
        }

        for col in rowsTableView.tableColumns {
            rowsTableView.removeTableColumn(col)
        }

        if let result {
            for (idx, name) in result.columns.enumerated() {
                let col = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("SQLite.Col.\(idx)"))
                col.title = name
                col.width = 135
                col.minWidth = 60
                col.resizingMask = .userResizingMask
                rowsTableView.addTableColumn(col)
            }
        }
        rowsTableView.reloadData()
    }

    func cancelPendingQueries() {
        queryTask?.cancel()
        queryTask = nil
    }

    private func loadTable(at index: Int) {
        guard tables.indices.contains(index), let url = databaseURL else { return }
        let table = tables[index]
        let limit = maxRows
        queryTask?.cancel()
        queryTask = Task { [weak self] in
            let result = try? await BackgroundWork.run(priority: .userInitiated) {
                try SQLiteReader.previewTable(named: table.name, at: url, maxRows: limit)
            }
            guard !Task.isCancelled, let self else { return }
            self.applyQueryResult(result, for: table)
        }
    }

    @discardableResult
    private func copySelectedRows() -> Bool {
        guard let currentQuery else { return false }
        let selected = rowsTableView.selectedRowIndexes
        guard !selected.isEmpty else { return false }
        let lines = selected.compactMap { rowIdx -> String? in
            guard currentQuery.rows.indices.contains(rowIdx) else { return nil }
            return currentQuery.rows[rowIdx].map(\.displayText).joined(separator: "\t")
        }
        guard !lines.isEmpty else { return false }
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        return pasteboard.setString(lines.joined(separator: "\n"), forType: .string)
    }
}

extension SQLitePreviewView: NSTableViewDataSource, NSTableViewDelegate {
    func numberOfRows(in tableView: NSTableView) -> Int {
        if tableView === tablesListView {
            return tables.count
        }
        return currentQuery?.rows.count ?? 0
    }

    func tableViewSelectionDidChange(_ notification: Notification) {
        guard !isApplyingProgrammaticSelection,
              let source = notification.object as? NSTableView, source === tablesListView else { return }
        let row = tablesListView.selectedRow
        if row >= 0 {
            loadTable(at: row)
        }
    }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        guard let tableColumn else { return nil }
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

        if tableView === tablesListView {
            guard tables.indices.contains(row) else { return nil }
            let info = tables[row]
            let countSuffix = info.rowCount.map { " (\($0))" } ?? ""
            label.font = .systemFont(ofSize: 12, weight: info.kind == "view" ? .regular : .medium)
            label.textColor = currentPalette?.text ?? .labelColor
            label.stringValue = "\(info.name)\(countSuffix)"
            return cell
        }

        guard let currentQuery, currentQuery.rows.indices.contains(row) else { return nil }
        let colIndex = Int(id.rawValue.replacingOccurrences(of: "SQLite.Col.", with: "")) ?? 0
        guard currentQuery.rows[row].indices.contains(colIndex) else { return nil }
        let value = currentQuery.rows[row][colIndex]

        if value.isNull {
            label.font = NSFontManager.shared.convert(
                NSFont.monospacedSystemFont(ofSize: 11.5, weight: .regular),
                toHaveTrait: .italicFontMask
            )
            label.textColor = .tertiaryLabelColor
        } else if value.isBlob {
            label.font = .monospacedSystemFont(ofSize: 11.5, weight: .medium)
            label.textColor = currentPalette?.link ?? .secondaryLabelColor
        } else {
            label.font = .monospacedDigitSystemFont(ofSize: 12, weight: .regular)
            label.textColor = currentPalette?.text ?? .labelColor
        }
        label.stringValue = value.displayText
        return cell
    }
}
