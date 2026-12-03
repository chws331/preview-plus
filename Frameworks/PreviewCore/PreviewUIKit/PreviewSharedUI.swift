//
//  PreviewSharedUI.swift
//  PreviewCore
//
//  Shared formatting, pasteboard, copy feedback, and NSTableView cell helpers.
//

import AppKit
import Foundation

@MainActor
public enum PreviewFormatting {
    public static let fileByteFormatter: ByteCountFormatter = {
        let formatter = ByteCountFormatter()
        formatter.countStyle = .file
        return formatter
    }()

    public static let binaryByteFormatter: ByteCountFormatter = {
        let formatter = ByteCountFormatter()
        formatter.countStyle = .binary
        return formatter
    }()
}

@MainActor
public enum PreviewPasteboard {
    @discardableResult
    public static func copy(_ text: String, beepOnFailure: Bool = true) -> Bool {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        let ok = pasteboard.setString(text, forType: .string)
        if !ok, beepOnFailure {
            NSSound.beep()
        }
        return ok
    }

    @discardableResult
    public static func copyFileURLs(_ urls: [URL], beepOnFailure: Bool = false) -> Bool {
        guard !urls.isEmpty else { return false }
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        let ok = pasteboard.writeObjects(urls as [NSURL])
        if !ok, beepOnFailure {
            NSSound.beep()
        }
        return ok
    }
}

@MainActor
public final class CopyButtonFeedbackController {
    private weak var button: NSButton?
    private let defaultTitle: String
    private let copiedTitle: String
    private var resetTask: Task<Void, Never>?

    public init(
        button: NSButton,
        defaultTitle: String = PreviewPreferencesStore.localizedCore("Copy", comment: "Copy button"),
        copiedTitle: String = PreviewPreferencesStore.localizedCore("Copied", comment: "Copied confirmation")
    ) {
        self.button = button
        self.defaultTitle = defaultTitle
        self.copiedTitle = copiedTitle
        button.title = defaultTitle
    }

    deinit {
        resetTask?.cancel()
    }

    public func triggerCopiedFeedback() {
        resetTask?.cancel()
        button?.title = copiedTitle
        resetTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled, let self else { return }
            self.button?.title = self.defaultTitle
            self.resetTask = nil
        }
    }

    public func reset() {
        resetTask?.cancel()
        resetTask = nil
        button?.title = defaultTitle
    }
}

@MainActor
public enum PreviewTableCellFactory {
    public static func makeTextCell(
        identifier: NSUserInterfaceItemIdentifier,
        in tableView: NSTableView,
        text: String,
        font: NSFont,
        textColor: NSColor = .labelColor,
        alignment: NSTextAlignment = .left,
        lineBreakMode: NSLineBreakMode = .byTruncatingTail,
        horizontalPadding: CGFloat = 4
    ) -> NSTableCellView {
        let cell: NSTableCellView
        let label: NSTextField

        if let reused = tableView.makeView(withIdentifier: identifier, owner: nil) as? NSTableCellView,
           let existingLabel = reused.textField {
            cell = reused
            label = existingLabel
        } else {
            cell = NSTableCellView()
            cell.identifier = identifier

            label = NSTextField(labelWithString: "")
            label.translatesAutoresizingMaskIntoConstraints = false
            label.lineBreakMode = lineBreakMode
            cell.textField = label
            cell.addSubview(label)

            NSLayoutConstraint.activate([
                label.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: horizontalPadding),
                label.trailingAnchor.constraint(equalTo: cell.trailingAnchor, constant: -horizontalPadding),
                label.centerYAnchor.constraint(equalTo: cell.centerYAnchor),
            ])
        }

        label.font = font
        label.textColor = textColor
        label.alignment = alignment
        label.lineBreakMode = lineBreakMode
        label.stringValue = text
        return cell
    }
}
