//
//  SamplePreviewController.swift
//  PreviewPlus
//

import AppKit
import Observation
import Quartz

struct SamplePreviewItem: Identifiable, Hashable {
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
            badge: "FOLDER",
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
    private var activeURL: URL?

    var selectedItem: SamplePreviewItem {
        SamplePreviewItem.all.first { $0.id == selectedID } ?? SamplePreviewItem.all[0]
    }

    func beginControl(of panel: QLPreviewPanel) {
        panel.dataSource = self
        panel.delegate = self
    }

    func endControl(of panel: QLPreviewPanel) {
        if panel.dataSource === self {
            panel.dataSource = nil
        }
        if panel.delegate === self {
            panel.delegate = nil
        }
    }

    func preview(_ item: SamplePreviewItem) {
        selectedID = item.id
        guard let url = item.url else { return }
        activeURL = url

        guard let panel = QLPreviewPanel.shared() else { return }
        if panel.isVisible {
            panel.updateController()
            panel.reloadData()
        } else {
            panel.makeKeyAndOrderFront(nil)
            panel.updateController()
            panel.reloadData()
        }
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
            activeURL == nil ? 0 : 1
        }
    }

    nonisolated func previewPanel(_ panel: QLPreviewPanel!, previewItemAt index: Int) -> (any QLPreviewItem)! {
        MainActor.assumeIsolated {
            activeURL as NSURL?
        }
    }
}
