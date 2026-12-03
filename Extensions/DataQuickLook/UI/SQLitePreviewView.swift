//
//  SQLitePreviewView.swift
//  DataQuickLook
//
//  Two-pane read-only SQLite table & schema inspector.
//

import AppKit
import PreviewCore

@MainActor
final class SQLitePreviewView: NSView {
    private let headerBar = PreviewHeaderBarView()
    private let splitView = NSSplitView()

    private let tablesScrollView = NSScrollView()
    private let tablesListView = FocusSafeTableView()

    private let rightPane = NSView()
    private let schemaContainer = NSView()
    private let schemaLabel = NSTextField(labelWithString: "")
    private let truncationBanner = TruncationBannerView()
    private let rowsScrollView = NSScrollView()
    private let rowsTableView = FocusSafeTableView()

    private var databaseURL: URL?
    private var tables: [SQLiteTableInfo] = []
    private var currentQuery: SQLiteQueryResult?
    private var cachedQueries: [String: SQLiteQueryResult] = [:]
    private var maxRows = 500
    private var queryTask: Task<Void, Never>?
    private var queryGeneration: UInt64 = 0
    private var isApplyingProgrammaticSelection = false
    private var needsInitialSplitPosition = false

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
        splitView.delegate = self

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

        // Right: Schema + Truncation/Error banner + Rows grid
        schemaContainer.translatesAutoresizingMaskIntoConstraints = false
        schemaContainer.wantsLayer = true

        schemaLabel.translatesAutoresizingMaskIntoConstraints = false
        schemaLabel.font = .monospacedSystemFont(ofSize: 11, weight: .regular)
        schemaLabel.textColor = .secondaryLabelColor
        schemaLabel.lineBreakMode = .byTruncatingTail
        schemaLabel.isSelectable = false
        schemaLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        let schemaSep = NSBox()
        schemaSep.translatesAutoresizingMaskIntoConstraints = false
        schemaSep.boxType = .separator

        schemaContainer.addSubview(schemaLabel)
        schemaContainer.addSubview(schemaSep)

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

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateNativeSurfaceColors()
    }

    override func layout() {
        super.layout()
        if needsInitialSplitPosition, splitView.bounds.width > 0 {
            needsInitialSplitPosition = false
            splitView.setPosition(185, ofDividerAt: 0)
        }
    }

    private func updateNativeSurfaceColors() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            layer?.backgroundColor = NSColor.textBackgroundColor.cgColor
            headerBar.layer?.backgroundColor = NSColor.windowBackgroundColor.cgColor
            schemaContainer.layer?.backgroundColor = NSColor.controlBackgroundColor.cgColor
        }
        tablesListView.backgroundColor = .textBackgroundColor
        tablesScrollView.backgroundColor = .textBackgroundColor
        rowsTableView.backgroundColor = .textBackgroundColor
        rowsScrollView.backgroundColor = .textBackgroundColor
    }

    func display(
        url: URL,
        tables: [SQLiteTableInfo],
        initialQuery: SQLiteQueryResult?,
        initialError: String?,
        maxRows: Int,
        appearanceMode: AppearanceMode
    ) {
        cancelPendingQueries()
        databaseURL = url
        self.tables = tables
        self.maxRows = maxRows
        cachedQueries.removeAll()
        if let first = tables.first, let initialQuery {
            cachedQueries[first.name] = initialQuery
        }
        tablesListView.hasUserClickedInside = false
        rowsTableView.hasUserClickedInside = false
        appearance = appearanceMode.preferredNSAppearance

        let fileSize = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize).map(Int64.init) ?? 0
        let sizeText = PreviewFormatting.fileByteFormatter.string(fromByteCount: fileSize)
        let tableCountText = String.localizedStringWithFormat(
            PreviewPreferencesStore.localizedCore("%d tables", comment: "SQLite table count"),
            tables.count
        )

        headerBar.configure(
            badge: "SQLITE",
            title: url.lastPathComponent,
            subtitle: "\(tableCountText) · \(sizeText)"
        )
        updateNativeSurfaceColors()

        tablesListView.reloadData()
        if !tables.isEmpty {
            isApplyingProgrammaticSelection = true
            tablesListView.selectRowIndexes(IndexSet(integer: 0), byExtendingSelection: false)
            isApplyingProgrammaticSelection = false
            applyQueryResult(initialQuery, errorMessage: initialError, for: tables[0])
        } else {
            schemaLabel.stringValue = PreviewPreferencesStore.localizedCore("No user tables found", comment: "Empty SQLite DB")
            schemaLabel.toolTip = nil
            applyQueryResult(nil, errorMessage: nil, for: nil)
        }

        needsInitialSplitPosition = true
        needsLayout = true
        assert(QuickLookFirstResponderPolicy.claimsFirstResponderOnLoad == false)
    }

    private func applyQueryResult(
        _ result: SQLiteQueryResult?,
        errorMessage: String?,
        for table: SQLiteTableInfo?
    ) {
        currentQuery = result
        if let table {
            let collapsedSQL = (table.sql ?? "").replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            schemaLabel.stringValue = collapsedSQL.isEmpty ? table.name : collapsedSQL
            schemaLabel.toolTip = table.sql
        } else {
            schemaLabel.toolTip = nil
        }

        if let errorMessage, !errorMessage.isEmpty {
            let prefix = PreviewPreferencesStore.localizedCore("Failed to query table.", comment: "SQLite query warning")
            truncationBanner.configure(customMessage: "\(prefix) \(errorMessage)")
            truncationBanner.setBannerVisible(true)
        } else if let result, result.isTruncated {
            truncationBanner.configure(
                customMessage: String.localizedStringWithFormat(
                    PreviewPreferencesStore.localizedCore("Showing the first %d rows", comment: "Row limit banner"),
                    result.rows.count
                )
            )
            truncationBanner.setBannerVisible(true)
        } else {
            truncationBanner.setBannerVisible(false)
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
        rowsScrollView.contentView.scroll(to: .zero)
        rowsScrollView.reflectScrolledClipView(rowsScrollView.contentView)
    }

    func cancelPendingQueries() {
        queryGeneration &+= 1
        queryTask?.cancel()
        queryTask = nil
    }

    private func loadTable(at index: Int) {
        guard tables.indices.contains(index), let url = databaseURL else { return }
        let table = tables[index]
        if let cached = cachedQueries[table.name] {
            cancelPendingQueries()
            applyQueryResult(cached, errorMessage: nil, for: table)
            return
        }
        let limit = maxRows
        queryTask?.cancel()
        queryGeneration &+= 1
        let generation = queryGeneration
        queryTask = Task { [weak self] in
            defer {
                if let self, self.queryGeneration == generation {
                    self.queryTask = nil
                }
            }
            do {
                let result = try await BackgroundWork.run(priority: .userInitiated) {
                    try SQLiteReader.previewTable(named: table.name, at: url, maxRows: limit)
                }
                guard !Task.isCancelled, let self, self.queryGeneration == generation else { return }
                self.cachedQueries[table.name] = result
                self.applyQueryResult(result, errorMessage: nil, for: table)
            } catch is CancellationError {
                return
            } catch {
                guard !Task.isCancelled, let self, self.queryGeneration == generation else { return }
                self.applyQueryResult(nil, errorMessage: error.localizedDescription, for: table)
            }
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
        return PreviewPasteboard.copy(lines.joined(separator: "\n"), beepOnFailure: false)
    }
}

extension SQLitePreviewView: NSSplitViewDelegate {
    func splitView(_ splitView: NSSplitView, constrainMinCoordinate proposedMinimumPosition: CGFloat, ofSubviewAt dividerIndex: Int) -> CGFloat {
        140
    }

    func splitView(_ splitView: NSSplitView, constrainMaxCoordinate proposedMaximumPosition: CGFloat, ofSubviewAt dividerIndex: Int) -> CGFloat {
        min(280, max(140, splitView.bounds.width - 240))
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

        if tableView === tablesListView {
            guard tables.indices.contains(row) else { return nil }
            let info = tables[row]
            let countSuffix = info.rowCount.map { " (\($0))" } ?? ""
            return PreviewTableCellFactory.makeTextCell(
                identifier: id,
                in: tableView,
                text: "\(info.name)\(countSuffix)",
                font: .systemFont(ofSize: 12, weight: info.kind == "view" ? .regular : .medium),
                textColor: .labelColor,
                horizontalPadding: 6
            )
        }

        guard let currentQuery, currentQuery.rows.indices.contains(row) else { return nil }
        let colIndex = Int(id.rawValue.replacingOccurrences(of: "SQLite.Col.", with: "")) ?? 0
        guard currentQuery.rows[row].indices.contains(colIndex) else { return nil }
        let value = currentQuery.rows[row][colIndex]

        let font: NSFont
        let textColor: NSColor
        if value.isNull {
            font = NSFontManager.shared.convert(
                NSFont.monospacedSystemFont(ofSize: 11.5, weight: .regular),
                toHaveTrait: .italicFontMask
            )
            textColor = .tertiaryLabelColor
        } else if value.isBlob {
            font = .monospacedSystemFont(ofSize: 11.5, weight: .medium)
            textColor = .secondaryLabelColor
        } else {
            font = .monospacedDigitSystemFont(ofSize: 12, weight: .regular)
            textColor = .labelColor
        }

        return PreviewTableCellFactory.makeTextCell(
            identifier: id,
            in: tableView,
            text: value.displayText,
            font: font,
            textColor: textColor,
            horizontalPadding: 6
        )
    }
}
