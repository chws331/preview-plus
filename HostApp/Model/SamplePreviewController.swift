//
//  SamplePreviewController.swift
//  PreviewPlus
//
//  Manages Quick Look panel previewing of bundled sample files.
//

import AppKit
import Observation
import PreviewCore
import Quartz

struct SamplePreviewItem: Identifiable {
    let id: String
    let title: String
    let subtitle: String
    let badge: String
    let iconName: String
    let resourceSubpath: String

    var url: URL? {
        guard let samplesRoot = Bundle.main.url(forResource: "Samples", withExtension: nil) else {
            return nil
        }
        return samplesRoot.appendingPathComponent(resourceSubpath)
    }

    static let all: [SamplePreviewItem] = [
        SamplePreviewItem(
            id: "folder",
            title: "SampleFolder",
            subtitle: L("Folder tree & sizes"),
            badge: PreviewPreferencesStore.localizedCore("FOLDER", comment: "Folder badge in Quick Look header"),
            iconName: "folder.fill",
            resourceSubpath: "SampleFolder"
        ),
        SamplePreviewItem(
            id: "archive",
            title: "sample-archive.zip",
            subtitle: L("ZIP archive preview"),
            badge: "ZIP",
            iconName: "doc.zipper",
            resourceSubpath: "sample-archive.zip"
        ),
        SamplePreviewItem(
            id: "markdown",
            title: "sample-markdown.md",
            subtitle: L("Markdown, math & diagrams"),
            badge: "MD",
            iconName: "doc.richtext.fill",
            resourceSubpath: "sample-markdown.md"
        ),
        SamplePreviewItem(
            id: "code",
            title: "sample-code.swift",
            subtitle: L("Syntax-highlighted source code"),
            badge: "SWIFT",
            iconName: "chevron.left.forwardslash.chevron.right",
            resourceSubpath: "sample-code.swift"
        ),
        SamplePreviewItem(
            id: "json",
            title: "sample-data.json",
            subtitle: L("JSON outline tree"),
            badge: "JSON",
            iconName: "curlybraces",
            resourceSubpath: "sample-data.json"
        ),
        SamplePreviewItem(
            id: "tsv",
            title: "sample-table.tsv",
            subtitle: L("TSV table preview"),
            badge: "TSV",
            iconName: "tablecells.fill",
            resourceSubpath: "sample-table.tsv"
        ),
        SamplePreviewItem(
            id: "sqlite",
            title: "sample-database.sqlite",
            subtitle: L("SQLite database inspector"),
            badge: "SQLITE",
            iconName: "cylinder.split.1x2.fill",
            resourceSubpath: "sample-database.sqlite"
        ),
    ]
}

@Observable
@MainActor
final class SamplePreviewController: NSObject, QLPreviewPanelDataSource, QLPreviewPanelDelegate {
    static let shared = SamplePreviewController()

    var selectedID: String = SamplePreviewItem.all[0].id

    @ObservationIgnored
    nonisolated(unsafe) private var panelIndexObservation: NSKeyValueObservation?

    deinit {
        panelIndexObservation?.invalidate()
    }

    var selectedItem: SamplePreviewItem {
        SamplePreviewItem.all.first { $0.id == selectedID } ?? SamplePreviewItem.all[0]
    }

    private var selectedIndex: Int {
        SamplePreviewItem.all.firstIndex { $0.id == selectedID } ?? 0
    }

    func syncSelectionFromPanelIndex(_ index: Int) {
        guard SamplePreviewItem.all.indices.contains(index) else { return }
        let id = SamplePreviewItem.all[index].id
        if selectedID != id {
            selectedID = id
        }
    }

    func beginControl(of panel: QLPreviewPanel) {
        panelIndexObservation?.invalidate()
        panel.dataSource = self
        panel.delegate = self
        panel.currentPreviewItemIndex = selectedIndex
        panelIndexObservation = panel.observe(\.currentPreviewItemIndex, options: [.new]) { [weak self] _, change in
            guard let index = change.newValue else { return }
            if Thread.isMainThread {
                MainActor.assumeIsolated {
                    self?.syncSelectionFromPanelIndex(index)
                }
            } else {
                Task { @MainActor [weak self] in
                    self?.syncSelectionFromPanelIndex(index)
                }
            }
        }
    }

    func endControl(of panel: QLPreviewPanel) {
        panelIndexObservation?.invalidate()
        panelIndexObservation = nil
        if panel.dataSource === self {
            panel.dataSource = nil
        }
        if panel.delegate === self {
            panel.delegate = nil
        }
        SettingsModel.shared.refreshFromExternalSources()
    }

    func select(_ item: SamplePreviewItem) {
        selectedID = item.id
        if let panel = QLPreviewPanel.shared(),
           panel.isVisible,
           panel.dataSource === self,
           let index = SamplePreviewItem.all.firstIndex(where: { $0.id == item.id }),
           panel.currentPreviewItemIndex != index {
            panel.currentPreviewItemIndex = index
        }
    }

    func moveSelection(by delta: Int) {
        let items = SamplePreviewItem.all
        guard !items.isEmpty else { return }
        if let panel = QLPreviewPanel.shared(),
           panel.isVisible,
           panel.dataSource === self {
            syncSelectionFromPanelIndex(panel.currentPreviewItemIndex)
        }
        let currentIndex = items.firstIndex { $0.id == selectedID } ?? 0
        let nextIndex = max(0, min(items.count - 1, currentIndex + delta))
        select(items[nextIndex])
    }

    func preview(_ item: SamplePreviewItem) {
        selectedID = item.id
        let index = SamplePreviewItem.all.firstIndex { $0.id == item.id } ?? 0

        guard let panel = QLPreviewPanel.shared() else { return }
        if !panel.isVisible {
            panel.makeKeyAndOrderFront(nil)
        }
        if panel.dataSource !== self {
            panel.updateController()
            panel.reloadData()
        }
        panel.currentPreviewItemIndex = index
    }

    func togglePreviewForSelected() {
        if let panel = QLPreviewPanel.shared(), panel.isVisible {
            panel.orderOut(nil)
            return
        }
        preview(selectedItem)
    }

    func revealInFinder(_ item: SamplePreviewItem) {
        guard let url = item.url else { return }
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    // MARK: - QLPreviewPanelDataSource

    nonisolated func numberOfPreviewItems(in panel: QLPreviewPanel!) -> Int {
        MainActor.assumeIsolated {
            SamplePreviewItem.all.count
        }
    }

    nonisolated func previewPanel(_ panel: QLPreviewPanel!, previewItemAt index: Int) -> (any QLPreviewItem)! {
        let url: URL? = MainActor.assumeIsolated {
            guard SamplePreviewItem.all.indices.contains(index) else { return nil }
            return SamplePreviewItem.all[index].url
        }
        return url as NSURL?
    }

    // MARK: - QLPreviewPanelDelegate

    nonisolated func previewPanel(_ panel: QLPreviewPanel!, handle event: NSEvent!) -> Bool {
        guard let event, event.type == .keyDown else { return false }
        let keyCode = event.keyCode
        return MainActor.assumeIsolated {
            if keyCode == 126 { // Up arrow
                moveSelection(by: -1)
                return true
            }
            if keyCode == 125 { // Down arrow
                moveSelection(by: 1)
                return true
            }
            return false
        }
    }
}
