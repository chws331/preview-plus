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
            subtitle: "Folder tree & recursive sizing",
            badge: "FOLDER",
            iconName: "folder.fill",
            resourceSubpath: "SampleFolder"
        ),
        SamplePreviewItem(
            id: "archive",
            title: "sample-archive.zip",
            subtitle: "ZIP archive via libarchive",
            badge: "ZIP",
            iconName: "doc.zipper",
            resourceSubpath: "sample-archive.zip"
        ),
        SamplePreviewItem(
            id: "markdown",
            title: "sample-markdown.md",
            subtitle: "Markdown, KaTeX math & diagrams",
            badge: "MD",
            iconName: "doc.richtext",
            resourceSubpath: "sample-markdown.md"
        ),
        SamplePreviewItem(
            id: "code",
            title: "sample-code.swift",
            subtitle: "AppKit native source highlighting",
            badge: "SWIFT",
            iconName: "chevron.left.forwardslash.chevron.right",
            resourceSubpath: "sample-code.swift"
        ),
        SamplePreviewItem(
            id: "json",
            title: "sample-data.json",
            subtitle: "Lazy JSON outline tree",
            badge: "JSON",
            iconName: "curlybraces",
            resourceSubpath: "sample-data.json"
        ),
        SamplePreviewItem(
            id: "csv",
            title: "sample-table.csv",
            subtitle: "Sticky-header CSV table",
            badge: "CSV",
            iconName: "tablecells",
            resourceSubpath: "sample-table.csv"
        ),
        SamplePreviewItem(
            id: "sqlite",
            title: "sample-database.sqlite",
            subtitle: "Read-only SQLite inspector",
            badge: "SQLITE",
            iconName: "cylinder.split.1x2",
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
