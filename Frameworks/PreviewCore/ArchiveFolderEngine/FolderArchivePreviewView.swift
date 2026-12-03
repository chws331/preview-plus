//
//  FolderArchivePreviewView.swift
//  PreviewCore
//

import AppKit
import UniformTypeIdentifiers

private struct UncheckedSendableBox<Value>: @unchecked Sendable {
    let value: Value
}

@MainActor
public final class FolderArchivePreviewView: NSView {
    public static let preferredSize = NSSize(width: 760, height: 520)

    private enum ColumnID {
        static let name = NSUserInterfaceItemIdentifier("PreviewColumn.name")

        static func identifier(for column: FolderPreviewColumn) -> NSUserInterfaceItemIdentifier {
            NSUserInterfaceItemIdentifier("PreviewColumn.\(column.rawValue)")
        }

        static func column(for identifier: NSUserInterfaceItemIdentifier) -> FolderPreviewColumn? {
            let prefix = "PreviewColumn."
            guard identifier.rawValue.hasPrefix(prefix) else { return nil }
            let raw = String(identifier.rawValue.dropFirst(prefix.count))
            return FolderPreviewColumn(rawValue: raw)
        }
    }

    private enum Mode {
        case none
        case folder(URL)
        case archive(URL, PreviewArchiveFormat)
    }

    // MARK: UI Elements

    private let headerBar = NSVisualEffectView()
    private let headerDivider = NSBox()
    private let headerIconView = NSImageView()
    private let headerTitleField = NSTextField(labelWithString: "")
    private let formatBadgeContainer = NSView()
    private let formatBadgeLabel = NSTextField(labelWithString: "")
    private let lockBadgeView = NSImageView()
    private let activitySpinner = NSProgressIndicator()
    private let summaryLabel = NSTextField(labelWithString: "")
    private let optionsButton = NSButton()

    private let scrollView = NSScrollView()
    private let outlineView = FocusSafeOutlineView()

    private let statusContainer = NSStackView()
    private let statusSpinner = NSProgressIndicator()
    private let statusIconView = NSImageView()
    private let statusTitleLabel = NSTextField(labelWithString: "")
    private let statusDetailLabel = NSTextField(wrappingLabelWithString: "")

    // MARK: State

    private var mode: Mode = .none
    private var settings = FolderPreviewSettings.current
    private var rootNodes: [PreviewNode] = []
    private var cachedRawArchiveEntries: [ArchiveRawEntry] = []
    private var archiveFileSize: Int64 = 0
    private var archiveSummary: ArchiveTreeSummary?
    private var isUpdatingSortDescriptors = false

    private let thumbnailLoader = PreviewThumbnailLoader()
    private var loadTask: Task<Void, Never>?
    private var folderSizingTask: Task<Void, Never>?
    private var dimensionTask: Task<Void, Never>?
    private var childLoadTasks: [ObjectIdentifier: Task<Void, Never>] = [:]
    private var loadGeneration: UInt64 = 0

    private lazy var dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return formatter
    }()

    // MARK: Initialization

    public override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setupHierarchy()
        setupOutlineColumns()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        loadTask?.cancel()
        folderSizingTask?.cancel()
        dimensionTask?.cancel()
        for task in childLoadTasks.values {
            task.cancel()
        }
    }

    // MARK: Public Entry Points

    public func resetForNewItem() {
        cancelRunningWork()
        mode = .none
        archiveFileSize = 0
        summaryLabel.stringValue = ""
        lockBadgeView.isHidden = true
        statusContainer.isHidden = true
        scrollView.isHidden = false
        outlineView.hasUserClickedInside = false
        rootNodes = []
        cachedRawArchiveEntries = []
        archiveSummary = nil
        thumbnailLoader.clearCache()
        outlineView.reloadData()
    }

    public func cancelRunningWork() {
        loadGeneration &+= 1
        loadTask?.cancel()
        loadTask = nil
        folderSizingTask?.cancel()
        folderSizingTask = nil
        dimensionTask?.cancel()
        dimensionTask = nil
        for task in childLoadTasks.values {
            task.cancel()
        }
        childLoadTasks.removeAll()
        thumbnailLoader.cancelAll()
        activitySpinner.stopAnimation(nil)
        activitySpinner.isHidden = true
    }

    public func displayFolder(at url: URL) {
        resetForNewItem()
        settings = FolderPreviewSettings.current
        appearance = AppearanceMode.current.preferredNSAppearance
        mode = .folder(url)

        configureHeader(
            url: url,
            badgeText: PreviewPreferencesStore.localizedCore("FOLDER", comment: "Folder badge in Quick Look header"),
            isEncrypted: false
        )
        syncColumnsWithSettings()
        syncSortDescriptorsWithSettings()
        reloadFolderContents(at: url)
    }

    public func displayArchive(at url: URL, format: PreviewArchiveFormat) {
        resetForNewItem()
        settings = FolderPreviewSettings.current
        appearance = AppearanceMode.current.preferredNSAppearance
        mode = .archive(url, format)

        let diskSize = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize).map(Int64.init) ?? 0
        archiveFileSize = diskSize

        configureHeader(
            url: url,
            badgeText: format.badgeTitle,
            isEncrypted: false
        )
        summaryLabel.stringValue = diskSize > 0 ? PreviewFormatting.fileByteFormatter.string(fromByteCount: diskSize) : ""
        syncColumnsWithSettings()
        syncSortDescriptorsWithSettings()

        showLoadingState(
            message: PreviewPreferencesStore.localizedCore("Reading archive…", comment: "Archive loading indicator")
        )

        let showsHiddenFiles = settings.showsHiddenFiles
        let sortField = settings.sortField
        let sortAscending = settings.sortAscending
        loadGeneration &+= 1
        let generation = loadGeneration

        loadTask = Task { [weak self] in
            defer {
                if let self, self.loadGeneration == generation {
                    self.loadTask = nil
                }
            }
            do {
                let payload = try await BackgroundWork.run(priority: .userInitiated) { () throws -> UncheckedSendableBox<(scanResult: ArchiveScanResult, roots: [PreviewNode], summary: ArchiveTreeSummary)> in
                    let scanResult = try ArchiveScanner.scan(url: url, format: format)
                    try BackgroundWork.checkCancellation()
                    let built = ArchiveTreeBuilder.build(
                        from: scanResult.rawEntries,
                        showsHiddenFiles: showsHiddenFiles,
                        sortField: sortField,
                        sortAscending: sortAscending,
                        isTruncated: scanResult.isTruncated
                    )
                    return UncheckedSendableBox(value: (scanResult, built.roots, built.summary))
                }
                guard !Task.isCancelled, let self, self.loadGeneration == generation else { return }
                let (scanResult, roots, summary) = payload.value
                self.applyArchiveResult(scanResult: scanResult, roots: roots, summary: summary)
                if self.settings.showsHiddenFiles != showsHiddenFiles
                    || self.settings.sortField != sortField
                    || self.settings.sortAscending != sortAscending {
                    self.rebuildArchiveTreeFromCache()
                }
            } catch is CancellationError {
                return
            } catch {
                guard !Task.isCancelled, let self, self.loadGeneration == generation else { return }
                self.applyArchiveError(error)
            }
        }
    }

    // MARK: Setup UI

    private func setupHierarchy() {
        wantsLayer = true

        headerBar.translatesAutoresizingMaskIntoConstraints = false
        headerBar.material = .headerView
        headerBar.blendingMode = .withinWindow
        headerBar.state = .followsWindowActiveState
        addSubview(headerBar)

        headerDivider.translatesAutoresizingMaskIntoConstraints = false
        headerDivider.boxType = .separator
        addSubview(headerDivider)

        headerIconView.translatesAutoresizingMaskIntoConstraints = false
        headerIconView.imageScaling = .scaleProportionallyUpOrDown

        headerTitleField.translatesAutoresizingMaskIntoConstraints = false
        headerTitleField.font = .systemFont(ofSize: 13, weight: .semibold)
        headerTitleField.textColor = .labelColor
        headerTitleField.lineBreakMode = .byTruncatingMiddle
        headerTitleField.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        formatBadgeContainer.translatesAutoresizingMaskIntoConstraints = false
        formatBadgeContainer.wantsLayer = true
        formatBadgeContainer.layer?.cornerRadius = 4
        formatBadgeContainer.layer?.backgroundColor = NSColor.quaternaryLabelColor.cgColor

        formatBadgeLabel.translatesAutoresizingMaskIntoConstraints = false
        formatBadgeLabel.font = .monospacedSystemFont(ofSize: 10, weight: .semibold)
        formatBadgeLabel.textColor = .secondaryLabelColor
        formatBadgeContainer.addSubview(formatBadgeLabel)

        lockBadgeView.translatesAutoresizingMaskIntoConstraints = false
        lockBadgeView.image = NSImage(
            systemSymbolName: "lock.fill",
            accessibilityDescription: PreviewPreferencesStore.localizedCore("Encrypted", comment: "Encrypted archive badge")
        )
        lockBadgeView.symbolConfiguration = .init(pointSize: 11, weight: .semibold)
        lockBadgeView.contentTintColor = .secondaryLabelColor
        lockBadgeView.isHidden = true

        activitySpinner.translatesAutoresizingMaskIntoConstraints = false
        activitySpinner.style = .spinning
        activitySpinner.controlSize = .small
        activitySpinner.isDisplayedWhenStopped = false
        activitySpinner.isHidden = true

        summaryLabel.translatesAutoresizingMaskIntoConstraints = false
        summaryLabel.font = .monospacedDigitSystemFont(ofSize: 11.5, weight: .regular)
        summaryLabel.textColor = .secondaryLabelColor
        summaryLabel.alignment = .right
        summaryLabel.lineBreakMode = .byTruncatingHead
        summaryLabel.setContentCompressionResistancePriority(.required, for: .horizontal)

        optionsButton.translatesAutoresizingMaskIntoConstraints = false
        optionsButton.bezelStyle = .accessoryBarAction
        optionsButton.isBordered = false
        optionsButton.image = NSImage(
            systemSymbolName: "ellipsis.circle",
            accessibilityDescription: PreviewPreferencesStore.localizedCore("Preview Options", comment: "Folder preview options button")
        )
        optionsButton.symbolConfiguration = .init(pointSize: 13, weight: .regular)
        optionsButton.contentTintColor = .secondaryLabelColor
        optionsButton.target = self
        optionsButton.action = #selector(showOptionsMenu(_:))

        let leadingStack = NSStackView(views: [
            headerIconView,
            headerTitleField,
            formatBadgeContainer,
            lockBadgeView
        ])
        leadingStack.translatesAutoresizingMaskIntoConstraints = false
        leadingStack.orientation = .horizontal
        leadingStack.alignment = .centerY
        leadingStack.spacing = 7

        let trailingStack = NSStackView(views: [
            activitySpinner,
            summaryLabel,
            optionsButton
        ])
        trailingStack.translatesAutoresizingMaskIntoConstraints = false
        trailingStack.orientation = .horizontal
        trailingStack.alignment = .centerY
        trailingStack.spacing = 8

        headerBar.addSubview(leadingStack)
        headerBar.addSubview(trailingStack)

        outlineView.delegate = self
        outlineView.dataSource = self
        outlineView.headerView = NSTableHeaderView()
        outlineView.headerView?.menu = makeHeaderContextMenu()
        outlineView.usesAlternatingRowBackgroundColors = true
        outlineView.rowHeight = 24
        outlineView.intercellSpacing = NSSize(width: 8, height: 0)
        outlineView.columnAutoresizingStyle = .firstColumnOnlyAutoresizingStyle
        outlineView.allowsMultipleSelection = true
        outlineView.allowsColumnReordering = false
        outlineView.allowsColumnResizing = true
        outlineView.style = .fullWidth
        outlineView.target = self
        outlineView.doubleAction = #selector(handleRowDoubleClick(_:))
        outlineView.menu = makeRowContextMenu()
        outlineView.onCopyShortcut = { [weak self] in
            self?.copySelectedNodesToPasteboard() ?? false
        }

        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.documentView = outlineView
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = false
        scrollView.autohidesScrollers = true
        scrollView.drawsBackground = true
        scrollView.borderType = .noBorder
        addSubview(scrollView)

        statusSpinner.style = .spinning
        statusSpinner.controlSize = .regular
        statusSpinner.isDisplayedWhenStopped = false

        statusIconView.symbolConfiguration = .init(pointSize: 28, weight: .regular)
        statusIconView.contentTintColor = .secondaryLabelColor

        statusTitleLabel.font = .systemFont(ofSize: 13, weight: .semibold)
        statusTitleLabel.textColor = .labelColor
        statusTitleLabel.alignment = .center

        statusDetailLabel.font = .systemFont(ofSize: 12)
        statusDetailLabel.textColor = .secondaryLabelColor
        statusDetailLabel.alignment = .center
        statusDetailLabel.maximumNumberOfLines = 3
        statusDetailLabel.preferredMaxLayoutWidth = 360

        statusContainer.translatesAutoresizingMaskIntoConstraints = false
        statusContainer.orientation = .vertical
        statusContainer.alignment = .centerX
        statusContainer.spacing = 8
        statusContainer.addArrangedSubview(statusSpinner)
        statusContainer.addArrangedSubview(statusIconView)
        statusContainer.addArrangedSubview(statusTitleLabel)
        statusContainer.addArrangedSubview(statusDetailLabel)
        statusContainer.isHidden = true
        addSubview(statusContainer)

        NSLayoutConstraint.activate([
            headerBar.topAnchor.constraint(equalTo: topAnchor),
            headerBar.leadingAnchor.constraint(equalTo: leadingAnchor),
            headerBar.trailingAnchor.constraint(equalTo: trailingAnchor),
            headerBar.heightAnchor.constraint(equalToConstant: 44),

            headerIconView.widthAnchor.constraint(equalToConstant: 22),
            headerIconView.heightAnchor.constraint(equalToConstant: 22),

            formatBadgeLabel.leadingAnchor.constraint(equalTo: formatBadgeContainer.leadingAnchor, constant: 6),
            formatBadgeLabel.trailingAnchor.constraint(equalTo: formatBadgeContainer.trailingAnchor, constant: -6),
            formatBadgeLabel.topAnchor.constraint(equalTo: formatBadgeContainer.topAnchor, constant: 2),
            formatBadgeLabel.bottomAnchor.constraint(equalTo: formatBadgeContainer.bottomAnchor, constant: -2),

            optionsButton.widthAnchor.constraint(equalToConstant: 22),
            optionsButton.heightAnchor.constraint(equalToConstant: 22),

            leadingStack.leadingAnchor.constraint(equalTo: headerBar.leadingAnchor, constant: 14),
            leadingStack.centerYAnchor.constraint(equalTo: headerBar.centerYAnchor),
            leadingStack.trailingAnchor.constraint(lessThanOrEqualTo: trailingStack.leadingAnchor, constant: -12),

            trailingStack.trailingAnchor.constraint(equalTo: headerBar.trailingAnchor, constant: -12),
            trailingStack.centerYAnchor.constraint(equalTo: headerBar.centerYAnchor),

            headerDivider.topAnchor.constraint(equalTo: headerBar.bottomAnchor),
            headerDivider.leadingAnchor.constraint(equalTo: leadingAnchor),
            headerDivider.trailingAnchor.constraint(equalTo: trailingAnchor),

            scrollView.topAnchor.constraint(equalTo: headerDivider.bottomAnchor),
            scrollView.leadingAnchor.constraint(equalTo: leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: bottomAnchor),

            statusContainer.centerXAnchor.constraint(equalTo: scrollView.centerXAnchor),
            statusContainer.centerYAnchor.constraint(equalTo: scrollView.centerYAnchor),
            statusContainer.leadingAnchor.constraint(greaterThanOrEqualTo: leadingAnchor, constant: 24),
            statusContainer.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -24)
        ])
    }

    public override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        effectiveAppearance.performAsCurrentDrawingAppearance {
            formatBadgeContainer.layer?.backgroundColor = NSColor.quaternaryLabelColor.cgColor
        }
    }

    private func setupOutlineColumns() {
        let nameColumn = NSTableColumn(identifier: ColumnID.name)
        nameColumn.title = PreviewPreferencesStore.localizedCore("Name", comment: "Outline Name column title")
        nameColumn.minWidth = 180
        nameColumn.width = 300
        nameColumn.resizingMask = [.autoresizingMask, .userResizingMask]
        nameColumn.sortDescriptorPrototype = NSSortDescriptor(
            key: FolderPreviewSortField.name.rawValue,
            ascending: true
        )
        outlineView.addTableColumn(nameColumn)
        outlineView.outlineTableColumn = nameColumn

        for column in FolderPreviewColumn.allCases {
            let tableColumn = NSTableColumn(identifier: ColumnID.identifier(for: column))
            tableColumn.title = localizedTitle(for: column)
            tableColumn.minWidth = column.minWidth
            tableColumn.width = column.defaultWidth
            tableColumn.resizingMask = .userResizingMask
            if column == .size || column == .dimensions {
                tableColumn.headerCell.alignment = .right
            }
            tableColumn.sortDescriptorPrototype = NSSortDescriptor(
                key: sortField(for: column).rawValue,
                ascending: column == .kind
            )
            tableColumn.isHidden = !settings.isColumnVisible(column)
            outlineView.addTableColumn(tableColumn)
        }
    }

    private func localizedTitle(for column: FolderPreviewColumn) -> String {
        switch column {
        case .size:
            return PreviewPreferencesStore.localizedCore("Size", comment: "Outline Size column title")
        case .dateModified:
            return PreviewPreferencesStore.localizedCore("Date Modified", comment: "Outline Date Modified column title")
        case .kind:
            return PreviewPreferencesStore.localizedCore("Kind", comment: "Outline Kind column title")
        case .dimensions:
            return PreviewPreferencesStore.localizedCore("Dimensions", comment: "Outline Dimensions column title")
        }
    }

    private func sortField(for column: FolderPreviewColumn) -> FolderPreviewSortField {
        switch column {
        case .size: return .size
        case .dateModified: return .dateModified
        case .kind: return .kind
        case .dimensions: return .dimensions
        }
    }

    private func syncColumnsWithSettings() {
        for column in FolderPreviewColumn.allCases {
            let id = ColumnID.identifier(for: column)
            let isHidden: Bool
            if case .archive = mode, column == .dimensions {
                isHidden = true
            } else {
                isHidden = !settings.isColumnVisible(column)
            }
            outlineView.tableColumn(withIdentifier: id)?.isHidden = isHidden
        }
    }

    private func syncSortDescriptorsWithSettings() {
        isUpdatingSortDescriptors = true
        defer { isUpdatingSortDescriptors = false }
        outlineView.sortDescriptors = [
            NSSortDescriptor(key: settings.sortField.rawValue, ascending: settings.sortAscending)
        ]
    }

    // MARK: Header & Overlay States

    private func configureHeader(url: URL, badgeText: String, isEncrypted: Bool) {
        let icon = NSWorkspace.shared.icon(forFile: url.path)
        icon.size = NSSize(width: 22, height: 22)
        headerIconView.image = icon
        headerTitleField.stringValue = url.lastPathComponent
        formatBadgeLabel.stringValue = badgeText
        lockBadgeView.isHidden = !isEncrypted
    }

    private func showLoadingState(message: String) {
        scrollView.isHidden = true
        statusContainer.isHidden = false
        statusSpinner.isHidden = false
        statusSpinner.startAnimation(nil)
        statusIconView.isHidden = true
        statusTitleLabel.stringValue = message
        statusDetailLabel.stringValue = ""
        statusDetailLabel.isHidden = true
    }

    private func showEmptyOrErrorState(symbolName: String, title: String, detail: String? = nil) {
        scrollView.isHidden = true
        statusSpinner.stopAnimation(nil)
        statusSpinner.isHidden = true
        statusIconView.image = NSImage(systemSymbolName: symbolName, accessibilityDescription: title)
        statusIconView.isHidden = false
        statusTitleLabel.stringValue = title
        if let detail, !detail.isEmpty {
            statusDetailLabel.stringValue = detail
            statusDetailLabel.isHidden = false
        } else {
            statusDetailLabel.stringValue = ""
            statusDetailLabel.isHidden = true
        }
        statusContainer.isHidden = false
    }

    private func showOutlineContent() {
        statusSpinner.stopAnimation(nil)
        statusContainer.isHidden = true
        scrollView.isHidden = false
    }

    // MARK: Folder Loading & Background Sizing

    private func reloadFolderContents(at url: URL) {
        loadTask?.cancel()
        folderSizingTask?.cancel()
        dimensionTask?.cancel()
        for task in childLoadTasks.values {
            task.cancel()
        }
        childLoadTasks.removeAll()
        loadGeneration &+= 1
        let generation = loadGeneration

        let showsHiddenFiles = settings.showsHiddenFiles
        let sortField = settings.sortField
        let sortAscending = settings.sortAscending

        loadTask = Task { [weak self] in
            defer {
                if let self, self.loadGeneration == generation {
                    self.loadTask = nil
                }
            }
            do {
                let nodesBox = try await BackgroundWork.run(priority: .userInitiated) {
                    let children = try DirectoryScanner.listChildren(
                        of: url,
                        showsHiddenFiles: showsHiddenFiles,
                        sortField: sortField,
                        sortAscending: sortAscending,
                        includeImageDimensions: false
                    )
                    return UncheckedSendableBox(value: children)
                }
                guard !Task.isCancelled, let self, self.loadGeneration == generation else { return }
                self.rootNodes = nodesBox.value

                if self.rootNodes.isEmpty {
                    self.updateFolderSummary()
                    self.showEmptyOrErrorState(
                        symbolName: "folder",
                        title: PreviewPreferencesStore.localizedCore("Empty Folder", comment: "Empty folder state title")
                    )
                } else {
                    self.showOutlineContent()
                    self.outlineView.reloadData()
                    self.updateFolderSummary()
                    self.scheduleFolderSizingIfNeeded()
                    self.scheduleMissingDimensionsScanIfNeeded()
                }
            } catch is CancellationError {
                return
            } catch {
                guard !Task.isCancelled, let self, self.loadGeneration == generation else { return }
                self.summaryLabel.stringValue = ""
                self.showEmptyOrErrorState(
                    symbolName: "exclamationmark.triangle",
                    title: PreviewPreferencesStore.localizedCore("Unable to Read Folder", comment: "Unreadable folder error title"),
                    detail: error.localizedDescription
                )
            }
        }
    }

    private func updateFolderSummary() {
        let folderCount = rootNodes.filter(\.isExpandableFolder).count
        let fileCount = rootNodes.count - folderCount
        let countText = formattedItemCounts(files: fileCount, folders: folderCount)

        let knownSum = rootNodes.reduce(into: Int64(0)) { acc, node in
            acc = ArchiveTreeBuilder.saturatingAdd(acc, node.byteSize ?? 0)
        }

        if knownSum > 0 {
            summaryLabel.stringValue = "\(countText) · \(PreviewFormatting.fileByteFormatter.string(fromByteCount: knownSum))"
        } else {
            summaryLabel.stringValue = countText
        }
    }

    private func scheduleFolderSizingIfNeeded() {
        folderSizingTask?.cancel()
        guard case .folder = mode, settings.calculatesFolderSizes else {
            activitySpinner.stopAnimation(nil)
            activitySpinner.isHidden = true
            return
        }

        let pending = collectUnsizedDirectoryNodes(in: rootNodes)
        guard !pending.isEmpty else {
            activitySpinner.stopAnimation(nil)
            activitySpinner.isHidden = true
            return
        }

        activitySpinner.isHidden = false
        activitySpinner.startAnimation(nil)

        let itemsToMeasure: [(PreviewNode, URL)] = pending.compactMap { node in
            guard let url = node.fileURL else { return nil }
            return (node, url)
        }

        folderSizingTask = Task { [weak self] in
            for (node, directoryURL) in itemsToMeasure {
                guard !Task.isCancelled else { return }
                let calculated = await BackgroundWork.run(priority: .utility) {
                    DirectoryScanner.calculateRecursiveByteSize(of: directoryURL)
                }
                guard !Task.isCancelled, let self else { return }
                guard let calculated else { continue }
                node.byteSize = calculated
                self.refreshDisplayedNode(node)
                self.updateFolderSummary()
            }

            guard !Task.isCancelled, let self else { return }
            self.activitySpinner.stopAnimation(nil)
            self.activitySpinner.isHidden = true
            if self.settings.sortField == .size {
                self.resortLoadedTreePreservingExpansion()
            }
        }
    }

    private func collectUnsizedDirectoryNodes(in nodes: [PreviewNode]) -> [PreviewNode] {
        var result: [PreviewNode] = []
        for node in nodes {
            if node.isDirectory && node.byteSize == nil {
                result.append(node)
            }
            if let children = node.children {
                result.append(contentsOf: collectUnsizedDirectoryNodes(in: children))
            }
        }
        return result
    }

    private func scheduleMissingDimensionsScanIfNeeded() {
        dimensionTask?.cancel()
        guard case .folder = mode, settings.isColumnVisible(.dimensions) else { return }

        let candidates = collectNodesMissingDimensions(in: rootNodes)
        guard !candidates.isEmpty else { return }

        dimensionTask = Task { [weak self] in
            for (node, url) in candidates {
                guard !Task.isCancelled else { return }
                let dims = await BackgroundWork.run(priority: .utility) {
                    DirectoryScanner.imageDimensions(for: url)
                }
                guard !Task.isCancelled, let self else { return }
                guard let dims else { continue }
                node.pixelDimensions = dims
                self.refreshDisplayedNode(node)
            }
            guard !Task.isCancelled, let self else { return }
            if self.settings.sortField == .dimensions {
                self.resortLoadedTreePreservingExpansion()
            }
        }
    }

    private func collectNodesMissingDimensions(in nodes: [PreviewNode]) -> [(PreviewNode, URL)] {
        var list: [(PreviewNode, URL)] = []
        for node in nodes {
            if !node.isDirectory,
               node.pixelDimensions == nil,
               let url = node.fileURL,
               DirectoryScanner.isImageType(node.contentType, filename: node.name) {
                list.append((node, url))
            }
            if let children = node.children {
                list.append(contentsOf: collectNodesMissingDimensions(in: children))
            }
        }
        return list
    }

    private func refreshDisplayedNode(_ node: PreviewNode) {
        let row = outlineView.row(forItem: node)
        guard row >= 0 else { return }
        outlineView.reloadData(
            forRowIndexes: IndexSet(integer: row),
            columnIndexes: IndexSet(integersIn: 0..<outlineView.numberOfColumns)
        )
    }

    // MARK: Archive Results

    private func applyArchiveResult(
        scanResult: ArchiveScanResult,
        roots: [PreviewNode],
        summary: ArchiveTreeSummary
    ) {
        cachedRawArchiveEntries = scanResult.rawEntries
        archiveFileSize = scanResult.archiveFileSize
        archiveSummary = summary
        rootNodes = roots

        lockBadgeView.isHidden = !summary.hasEncryptedEntries
        updateArchiveSummaryLabel(summary)

        if roots.isEmpty {
            showEmptyOrErrorState(
                symbolName: "archivebox",
                title: PreviewPreferencesStore.localizedCore("Empty Archive", comment: "Empty archive state title")
            )
            return
        }

        showOutlineContent()
        outlineView.reloadData()

        if roots.count == 1, let singleRoot = roots.first, singleRoot.isExpandableFolder {
            outlineView.expandItem(singleRoot)
        }
    }

    private func applyArchiveError(_ error: Error) {
        if let archiveError = error as? ArchiveScanError, archiveError == .encryptedHeaders {
            lockBadgeView.isHidden = false
            showEmptyOrErrorState(
                symbolName: "lock.doc.fill",
                title: PreviewPreferencesStore.localizedCore("Password-Protected Archive", comment: "Encrypted archive title"),
                detail: archiveError.localizedDescription
            )
        } else {
            showEmptyOrErrorState(
                symbolName: "exclamationmark.triangle",
                title: PreviewPreferencesStore.localizedCore("Unable to Read Archive", comment: "Unreadable archive title"),
                detail: error.localizedDescription
            )
        }
    }

    private func updateArchiveSummaryLabel(_ summary: ArchiveTreeSummary) {
        var parts: [String] = []
        parts.append(formattedItemCounts(files: summary.fileCount, folders: summary.folderCount))

        let compressedStr = PreviewFormatting.fileByteFormatter.string(fromByteCount: archiveFileSize)
        if summary.totalUncompressedBytes > 0 {
            let uncompressedStr = PreviewFormatting.fileByteFormatter.string(fromByteCount: summary.totalUncompressedBytes)
            parts.append("\(compressedStr) → \(uncompressedStr)")
        } else if archiveFileSize > 0 {
            parts.append(compressedStr)
        }

        if summary.isTruncated {
            parts.append(PreviewPreferencesStore.localizedCore("Truncated", comment: "Truncated large archive indicator"))
        }

        summaryLabel.stringValue = parts.joined(separator: " · ")
    }

    private func formattedItemCounts(files: Int, folders: Int) -> String {
        if folders == 0 {
            return String.localizedStringWithFormat(
                PreviewPreferencesStore.localizedCore("%d files", comment: "File count in header"),
                files
            )
        }
        if files == 0 {
            return String.localizedStringWithFormat(
                PreviewPreferencesStore.localizedCore("%d folders", comment: "Folder count in header"),
                folders
            )
        }
        let foldersText = String.localizedStringWithFormat(
            PreviewPreferencesStore.localizedCore("%d folders", comment: "Folder count in header"),
            folders
        )
        let filesText = String.localizedStringWithFormat(
            PreviewPreferencesStore.localizedCore("%d files", comment: "File count in header"),
            files
        )
        return "\(foldersText), \(filesText)"
    }

    // MARK: Sorting & Preferences Updates

    private func resortLoadedTreePreservingExpansion() {
        let expanded = currentlyExpandedNodes(in: rootNodes)
        rootNodes = ArchiveTreeBuilder.resortTree(
            rootNodes,
            by: settings.sortField,
            ascending: settings.sortAscending
        )
        outlineView.reloadData()
        for node in expanded {
            outlineView.expandItem(node)
        }
    }

    private func currentlyExpandedNodes(in nodes: [PreviewNode]) -> [PreviewNode] {
        var expanded: [PreviewNode] = []
        for node in nodes where outlineView.isItemExpanded(node) {
            expanded.append(node)
            if let children = node.children {
                expanded.append(contentsOf: currentlyExpandedNodes(in: children))
            }
        }
        return expanded
    }

    private func persistSettingsAndApply() {
        FolderPreviewSettings.current = settings
        syncColumnsWithSettings()
    }

    // MARK: Menus & Actions

    private func makeHeaderContextMenu() -> NSMenu {
        let menu = NSMenu()
        menu.delegate = self
        menu.identifier = NSUserInterfaceItemIdentifier("PreviewHeaderMenu")
        return menu
    }

    private func makeRowContextMenu() -> NSMenu {
        let menu = NSMenu()
        menu.delegate = self
        menu.identifier = NSUserInterfaceItemIdentifier("PreviewRowMenu")
        return menu
    }

    @objc private func showOptionsMenu(_ sender: NSButton) {
        let menu = NSMenu()
        populateOptionsMenu(menu, includeViewSettings: true)
        let point = NSPoint(x: 0, y: sender.bounds.maxY + 4)
        menu.popUp(positioning: nil, at: point, in: sender)
    }

    private func populateOptionsMenu(_ menu: NSMenu, includeViewSettings: Bool) {
        menu.removeAllItems()

        for column in FolderPreviewColumn.allCases {
            if case .archive = mode, column == .dimensions {
                continue
            }
            let item = NSMenuItem(
                title: localizedTitle(for: column),
                action: #selector(toggleColumnVisibility(_:)),
                keyEquivalent: ""
            )
            item.target = self
            item.representedObject = column.rawValue
            item.state = settings.isColumnVisible(column) ? .on : .off
            menu.addItem(item)
        }

        guard includeViewSettings else { return }
        menu.addItem(.separator())

        let hiddenItem = NSMenuItem(
            title: PreviewPreferencesStore.localizedCore("Show Hidden Files", comment: "Toggle hidden files in preview"),
            action: #selector(toggleShowsHiddenFiles(_:)),
            keyEquivalent: ""
        )
        hiddenItem.target = self
        hiddenItem.state = settings.showsHiddenFiles ? .on : .off
        menu.addItem(hiddenItem)

        guard case .folder = mode else { return }

        let thumbItem = NSMenuItem(
            title: PreviewPreferencesStore.localizedCore("Show Icon Previews", comment: "Toggle media thumbnails in preview"),
            action: #selector(toggleShowsThumbnails(_:)),
            keyEquivalent: ""
        )
        thumbItem.target = self
        thumbItem.state = settings.showsThumbnails ? .on : .off
        menu.addItem(thumbItem)

        let sizesItem = NSMenuItem(
            title: PreviewPreferencesStore.localizedCore("Calculate Folder Sizes", comment: "Toggle recursive folder sizes in preview"),
            action: #selector(toggleCalculatesFolderSizes(_:)),
            keyEquivalent: ""
        )
        sizesItem.target = self
        sizesItem.state = settings.calculatesFolderSizes ? .on : .off
        menu.addItem(sizesItem)
    }

    @objc private func toggleColumnVisibility(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String,
              let column = FolderPreviewColumn(rawValue: raw) else { return }
        let newVisible = !settings.isColumnVisible(column)
        settings.setColumn(column, visible: newVisible)
        persistSettingsAndApply()
        if column == .dimensions && newVisible {
            scheduleMissingDimensionsScanIfNeeded()
        }
    }

    private func rebuildArchiveTreeFromCache() {
        guard archiveSummary != nil else { return }
        loadTask?.cancel()
        loadGeneration &+= 1
        let generation = loadGeneration
        let rawEntries = cachedRawArchiveEntries
        let showsHidden = settings.showsHiddenFiles
        let sortField = settings.sortField
        let sortAscending = settings.sortAscending
        let isTruncated = archiveSummary?.isTruncated ?? false

        loadTask = Task { [weak self] in
            defer {
                if let self, self.loadGeneration == generation {
                    self.loadTask = nil
                }
            }
            let builtBox = await BackgroundWork.run(priority: .userInitiated) {
                let built = ArchiveTreeBuilder.build(
                    from: rawEntries,
                    showsHiddenFiles: showsHidden,
                    sortField: sortField,
                    sortAscending: sortAscending,
                    isTruncated: isTruncated
                )
                return UncheckedSendableBox(value: built)
            }
            guard !Task.isCancelled, let self, self.loadGeneration == generation else { return }
            let built = builtBox.value
            self.rootNodes = built.roots
            self.archiveSummary = built.summary
            self.updateArchiveSummaryLabel(built.summary)
            if self.rootNodes.isEmpty {
                self.showEmptyOrErrorState(
                    symbolName: "archivebox",
                    title: PreviewPreferencesStore.localizedCore("Empty Archive", comment: "Empty archive state title")
                )
            } else {
                self.showOutlineContent()
                self.outlineView.reloadData()
                if self.rootNodes.count == 1, let first = self.rootNodes.first, first.isExpandableFolder {
                    self.outlineView.expandItem(first)
                }
            }
        }
    }

    @objc private func toggleShowsHiddenFiles(_ _: NSMenuItem) {
        settings.showsHiddenFiles.toggle()
        FolderPreviewSettings.current = settings

        switch mode {
        case .none:
            break
        case .folder(let url):
            reloadFolderContents(at: url)
        case .archive:
            rebuildArchiveTreeFromCache()
        }
    }

    @objc private func toggleShowsThumbnails(_ _: NSMenuItem) {
        settings.showsThumbnails.toggle()
        FolderPreviewSettings.current = settings
        if !settings.showsThumbnails {
            thumbnailLoader.cancelAll()
        }
        outlineView.reloadData()
    }

    @objc private func toggleCalculatesFolderSizes(_ _: NSMenuItem) {
        settings.calculatesFolderSizes.toggle()
        FolderPreviewSettings.current = settings
        if settings.calculatesFolderSizes {
            scheduleFolderSizingIfNeeded()
        } else {
            folderSizingTask?.cancel()
            folderSizingTask = nil
            activitySpinner.stopAnimation(nil)
            activitySpinner.isHidden = true
        }
    }

    @objc private func handleRowDoubleClick(_ _: Any?) {
        let row = outlineView.clickedRow
        guard row >= 0, let node = outlineView.item(atRow: row) as? PreviewNode else { return }
        guard node.isExpandableFolder else { return }
        if outlineView.isItemExpanded(node) {
            outlineView.collapseItem(node)
        } else {
            outlineView.expandItem(node)
        }
    }

    private func targetNodesForAction() -> [PreviewNode] {
        let clicked = outlineView.clickedRow
        let selected = outlineView.selectedRowIndexes
        if clicked >= 0 {
            if selected.contains(clicked) {
                return selected.compactMap { outlineView.item(atRow: $0) as? PreviewNode }
            }
            if let single = outlineView.item(atRow: clicked) as? PreviewNode {
                return [single]
            }
        }
        return selected.compactMap { outlineView.item(atRow: $0) as? PreviewNode }
    }

    @discardableResult
    private func copySelectedNodesToPasteboard() -> Bool {
        let nodes = outlineView.selectedRowIndexes.compactMap {
            outlineView.item(atRow: $0) as? PreviewNode
        }
        guard !nodes.isEmpty else { return false }

        let fileURLs = nodes.compactMap(\.fileURL)
        if fileURLs.count == nodes.count {
            return PreviewPasteboard.copyFileURLs(fileURLs)
        } else {
            return PreviewPasteboard.copy(nodes.map(\.relativePath).joined(separator: "\n"), beepOnFailure: false)
        }
    }

    @objc private func copyItemFiles(_ _: NSMenuItem) {
        let urls = targetNodesForAction().compactMap(\.fileURL)
        PreviewPasteboard.copyFileURLs(urls)
    }

    @objc private func copyItemNames(_ _: NSMenuItem) {
        let names = targetNodesForAction().map(\.name)
        guard !names.isEmpty else { return }
        PreviewPasteboard.copy(names.joined(separator: "\n"), beepOnFailure: false)
    }

    @objc private func copyItemPaths(_ _: NSMenuItem) {
        let paths = targetNodesForAction().map { node in
            node.fileURL?.path ?? node.relativePath
        }
        guard !paths.isEmpty else { return }
        PreviewPasteboard.copy(paths.joined(separator: "\n"), beepOnFailure: false)
    }

    @objc private func showItemsInFinder(_ _: NSMenuItem) {
        let urls = targetNodesForAction().compactMap(\.fileURL)
        guard !urls.isEmpty else { return }
        NSWorkspace.shared.activateFileViewerSelecting(urls)
    }

    // MARK: Lazy Subfolder Loading

    private func childrenCount(for node: PreviewNode) -> Int {
        if let existing = node.children {
            return existing.count
        }
        guard node.isExpandableFolder, let directoryURL = node.fileURL else {
            node.children = []
            return 0
        }

        let nodeID = ObjectIdentifier(node)
        guard childLoadTasks[nodeID] == nil else {
            return 0
        }

        let generation = loadGeneration
        let relativePrefix = node.relativePath
        let showsHidden = settings.showsHiddenFiles
        let sortField = settings.sortField
        let sortAscending = settings.sortAscending

        let task = Task { [weak self] in
            defer {
                if let self, self.loadGeneration == generation {
                    self.childLoadTasks.removeValue(forKey: nodeID)
                }
            }
            do {
                let loadedBox = try await BackgroundWork.run(priority: .userInitiated) {
                    let loaded = try DirectoryScanner.listChildren(
                        of: directoryURL,
                        relativePrefix: relativePrefix,
                        showsHiddenFiles: showsHidden,
                        sortField: sortField,
                        sortAscending: sortAscending,
                        includeImageDimensions: false
                    )
                    return UncheckedSendableBox(value: loaded)
                }
                guard !Task.isCancelled, let self, self.loadGeneration == generation else { return }
                let loaded = loadedBox.value
                node.children = loaded
                self.outlineView.reloadItem(node, reloadChildren: true)
                if self.settings.calculatesFolderSizes,
                   loaded.contains(where: { $0.isDirectory && $0.byteSize == nil }) {
                    self.scheduleFolderSizingIfNeeded()
                }
                if self.settings.isColumnVisible(.dimensions) {
                    self.scheduleMissingDimensionsScanIfNeeded()
                }
            } catch is CancellationError {
                return
            } catch {
                guard !Task.isCancelled, let self, self.loadGeneration == generation else { return }
                node.children = []
                self.outlineView.reloadItem(node, reloadChildren: true)
            }
        }
        childLoadTasks[nodeID] = task
        return 0
    }
}

// MARK: - NSMenuDelegate

extension FolderArchivePreviewView: NSMenuDelegate {
    public func menuNeedsUpdate(_ menu: NSMenu) {
        if menu.identifier?.rawValue == "PreviewHeaderMenu" {
            populateOptionsMenu(menu, includeViewSettings: true)
            return
        }

        menu.removeAllItems()
        let nodes = targetNodesForAction()
        guard !nodes.isEmpty else { return }

        let hasLocalURLs = nodes.allSatisfy { $0.fileURL != nil }
        if hasLocalURLs {
            let showItem = NSMenuItem(
                title: PreviewPreferencesStore.localizedCore("Show in Finder", comment: "Context menu Show in Finder"),
                action: #selector(showItemsInFinder(_:)),
                keyEquivalent: ""
            )
            showItem.target = self
            menu.addItem(showItem)
            menu.addItem(.separator())

            let copyFileItem = NSMenuItem(
                title: PreviewPreferencesStore.localizedCore("Copy", comment: "Quick Look copy button"),
                action: #selector(copyItemFiles(_:)),
                keyEquivalent: ""
            )
            copyFileItem.target = self
            menu.addItem(copyFileItem)
        }

        let copyNameItem = NSMenuItem(
            title: PreviewPreferencesStore.localizedCore("Copy Name", comment: "Context menu Copy Name"),
            action: #selector(copyItemNames(_:)),
            keyEquivalent: ""
        )
        copyNameItem.target = self
        menu.addItem(copyNameItem)

        let copyPathItem = NSMenuItem(
            title: PreviewPreferencesStore.localizedCore("Copy Path", comment: "Context menu Copy Path"),
            action: #selector(copyItemPaths(_:)),
            keyEquivalent: ""
        )
        copyPathItem.target = self
        menu.addItem(copyPathItem)
    }
}

// MARK: - NSOutlineViewDataSource & Delegate

extension FolderArchivePreviewView: NSOutlineViewDataSource, NSOutlineViewDelegate {
    public func outlineView(_ outlineView: NSOutlineView, numberOfChildrenOfItem item: Any?) -> Int {
        guard let node = item as? PreviewNode else {
            return rootNodes.count
        }
        return childrenCount(for: node)
    }

    public func outlineView(_ outlineView: NSOutlineView, child index: Int, ofItem item: Any?) -> Any {
        guard let node = item as? PreviewNode else {
            return rootNodes[index]
        }
        return node.children![index]
    }

    public func outlineView(_ outlineView: NSOutlineView, isItemExpandable item: Any) -> Bool {
        guard let node = item as? PreviewNode else { return false }
        return node.isExpandableFolder
    }

    public func outlineView(_ outlineView: NSOutlineView, sortDescriptorsDidChange oldDescriptors: [NSSortDescriptor]) {
        guard !isUpdatingSortDescriptors,
              let primary = outlineView.sortDescriptors.first,
              let key = primary.key,
              let field = FolderPreviewSortField(rawValue: key) else { return }

        settings.sortField = field
        settings.sortAscending = primary.ascending
        FolderPreviewSettings.current = settings
        resortLoadedTreePreservingExpansion()
    }

    public func outlineView(_ outlineView: NSOutlineView, viewFor tableColumn: NSTableColumn?, item: Any) -> NSView? {
        guard let tableColumn, let node = item as? PreviewNode else { return nil }

        if tableColumn.identifier == ColumnID.name {
            return makeNameCell(for: node, in: outlineView)
        }

        guard let column = ColumnID.column(for: tableColumn.identifier) else { return nil }
        let text: String
        let alignment: NSTextAlignment
        let usesMonospacedDigits: Bool

        switch column {
        case .size:
            text = node.byteSize.map { PreviewFormatting.fileByteFormatter.string(fromByteCount: $0) } ?? "—"
            alignment = .right
            usesMonospacedDigits = true
        case .dateModified:
            text = node.modifiedDate.map { dateFormatter.string(from: $0) } ?? "—"
            alignment = .left
            usesMonospacedDigits = true
        case .kind:
            text = node.kindDescription
            alignment = .left
            usesMonospacedDigits = false
        case .dimensions:
            text = node.pixelDimensions?.formatted ?? "—"
            alignment = .right
            usesMonospacedDigits = true
        }

        return makeMetadataCell(
            identifier: tableColumn.identifier,
            text: text,
            alignment: alignment,
            monospacedDigits: usesMonospacedDigits,
            dimmed: node.isHidden,
            in: outlineView
        )
    }

    private func makeNameCell(for node: PreviewNode, in outlineView: NSOutlineView) -> NSTableCellView {
        let cellID = NSUserInterfaceItemIdentifier("PreviewNameCell")
        let cell: NSTableCellView
        let iconView: NSImageView
        let textField: NSTextField
        let lockIcon: NSImageView

        if let reused = outlineView.makeView(withIdentifier: cellID, owner: nil) as? NSTableCellView,
           let img = reused.imageView,
           let txt = reused.textField,
           let lock = reused.subviews.first(where: { $0.identifier?.rawValue == "LockBadge" }) as? NSImageView {
            cell = reused
            iconView = img
            textField = txt
            lockIcon = lock
        } else {
            cell = NSTableCellView()
            cell.identifier = cellID

            iconView = NSImageView()
            iconView.translatesAutoresizingMaskIntoConstraints = false
            iconView.imageScaling = .scaleProportionallyUpOrDown
            iconView.wantsLayer = true
            iconView.layer?.cornerRadius = 2.5
            iconView.layer?.masksToBounds = true

            textField = NSTextField(labelWithString: "")
            textField.translatesAutoresizingMaskIntoConstraints = false
            textField.font = .systemFont(ofSize: 12.5)
            textField.lineBreakMode = .byTruncatingMiddle
            textField.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

            lockIcon = NSImageView()
            lockIcon.identifier = NSUserInterfaceItemIdentifier("LockBadge")
            lockIcon.translatesAutoresizingMaskIntoConstraints = false
            lockIcon.image = NSImage(systemSymbolName: "lock.fill", accessibilityDescription: nil)
            lockIcon.symbolConfiguration = .init(pointSize: 10, weight: .medium)
            lockIcon.contentTintColor = .tertiaryLabelColor

            cell.imageView = iconView
            cell.textField = textField
            cell.addSubview(iconView)
            cell.addSubview(textField)
            cell.addSubview(lockIcon)

            NSLayoutConstraint.activate([
                iconView.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 2),
                iconView.centerYAnchor.constraint(equalTo: cell.centerYAnchor),
                iconView.widthAnchor.constraint(equalToConstant: 18),
                iconView.heightAnchor.constraint(equalToConstant: 18),

                textField.leadingAnchor.constraint(equalTo: iconView.trailingAnchor, constant: 6),
                textField.centerYAnchor.constraint(equalTo: cell.centerYAnchor),
                textField.trailingAnchor.constraint(lessThanOrEqualTo: lockIcon.leadingAnchor, constant: -4),

                lockIcon.trailingAnchor.constraint(equalTo: cell.trailingAnchor, constant: -4),
                lockIcon.centerYAnchor.constraint(equalTo: cell.centerYAnchor),
                lockIcon.widthAnchor.constraint(equalToConstant: 12),
                lockIcon.heightAnchor.constraint(equalToConstant: 12)
            ])
        }

        textField.stringValue = node.name
        textField.textColor = node.isHidden ? .secondaryLabelColor : .labelColor
        iconView.alphaValue = node.isHidden ? 0.6 : 1.0
        iconView.image = thumbnailLoader.icon(
            for: node,
            allowsThumbnails: settings.showsThumbnails,
            pointSize: 18
        )
        lockIcon.isHidden = !node.isEncrypted

        if settings.showsThumbnails,
           thumbnailLoader.isEligibleForThumbnail(node),
           !thumbnailLoader.hasCachedThumbnail(for: node, pointSize: 18) {
            let scale = window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 2.0
            thumbnailLoader.requestThumbnailIfNeeded(for: node, scale: scale, pointSize: 18) { [weak self] thumb in
                guard let self else { return }
                let currentRow = self.outlineView.row(forItem: node)
                guard currentRow >= 0,
                      let visibleCell = self.outlineView.view(
                          atColumn: 0,
                          row: currentRow,
                          makeIfNecessary: false
                      ) as? NSTableCellView else { return }
                visibleCell.imageView?.image = thumb
            }
        }

        return cell
    }

    private func makeMetadataCell(
        identifier: NSUserInterfaceItemIdentifier,
        text: String,
        alignment: NSTextAlignment,
        monospacedDigits: Bool,
        dimmed: Bool,
        in outlineView: NSOutlineView
    ) -> NSTableCellView {
        let font = monospacedDigits
            ? NSFont.monospacedDigitSystemFont(ofSize: 11.5, weight: .regular)
            : NSFont.systemFont(ofSize: 11.5, weight: .regular)
        return PreviewTableCellFactory.makeTextCell(
            identifier: identifier,
            in: outlineView,
            text: text,
            font: font,
            textColor: dimmed ? .tertiaryLabelColor : .secondaryLabelColor,
            alignment: alignment
        )
    }
}
