//
//  PreviewViewController.swift
//  ArchiveFolderQuickLook
//

import Cocoa
import PreviewCore
import Quartz

@MainActor
final class PreviewViewController: NSViewController, QLPreviewingController {
    private let previewView = FolderArchivePreviewView()

    override func loadView() {
        let container = NSView(frame: NSRect(origin: .zero, size: FolderArchivePreviewView.preferredSize))
        previewView.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(previewView)
        NSLayoutConstraint.activate([
            previewView.topAnchor.constraint(equalTo: container.topAnchor),
            previewView.bottomAnchor.constraint(equalTo: container.bottomAnchor),
            previewView.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            previewView.trailingAnchor.constraint(equalTo: container.trailingAnchor),
        ])
        view = container
        preferredContentSize = FolderArchivePreviewView.preferredSize
    }

    override func viewDidDisappear() {
        super.viewDidDisappear()
        previewView.cancelRunningWork()
    }

    func preparePreviewOfFile(at url: URL) async throws {
        assert(QuickLookFirstResponderPolicy.claimsFirstResponderOnLoad == false)

        switch PreviewTargetClassifier.classify(url: url) {
        case .folder:
            loadViewIfNeeded()
            preferredContentSize = FolderArchivePreviewView.preferredSize
            previewView.displayFolder(at: url)

        case .archive(let format):
            try IgnoredExtensionsSetting.guardNotIgnored(url: url, group: .archiveFolder)
            loadViewIfNeeded()
            preferredContentSize = FolderArchivePreviewView.preferredSize
            previewView.displayArchive(at: url, format: format)

        case .markdown, .mermaid, .jupyterNotebook, .code, .data, .unsupportedPackage:
            throw CocoaError(.featureUnsupported)
        }
    }
}
