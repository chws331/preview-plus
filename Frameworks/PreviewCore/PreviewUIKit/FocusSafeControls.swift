//
//  FocusSafeControls.swift
//  PreviewCore
//

import AppKit

@MainActor
public final class FocusSafeOutlineView: NSOutlineView {
    public var hasUserClickedInside = false
    public var onCopyShortcut: (() -> Bool)?

    public override var acceptsFirstResponder: Bool {
        assert(QuickLookFirstResponderPolicy.claimsFirstResponderOnLoad == false)
        return hasUserClickedInside
    }

    public override func mouseDown(with event: NSEvent) {
        claimFocusFromUserClick()
        super.mouseDown(with: event)
    }

    public override func rightMouseDown(with event: NSEvent) {
        claimFocusFromUserClick()
        super.rightMouseDown(with: event)
    }

    public override func performKeyEquivalent(with event: NSEvent) -> Bool {
        guard hasUserClickedInside,
              event.type == .keyDown,
              let command = QuickLookEditingCommands.command(
                  forCharactersIgnoringModifiers: event.charactersIgnoringModifiers,
                  modifierFlags: event.modifierFlags.rawValue
              ) else {
            return super.performKeyEquivalent(with: event)
        }

        switch command {
        case .selectAll:
            selectAll(nil)
            return true
        case .copy:
            if let onCopyShortcut, onCopyShortcut() {
                return true
            }
        }
        return super.performKeyEquivalent(with: event)
    }

    private func claimFocusFromUserClick() {
        hasUserClickedInside = true
        window?.makeFirstResponder(self)
    }
}

@MainActor
public final class FocusSafeTableView: NSTableView {
    public var hasUserClickedInside = false
    public var onCopyShortcut: (() -> Bool)?

    public override var acceptsFirstResponder: Bool {
        assert(QuickLookFirstResponderPolicy.claimsFirstResponderOnLoad == false)
        return hasUserClickedInside
    }

    public override func mouseDown(with event: NSEvent) {
        claimFocusFromUserClick()
        super.mouseDown(with: event)
    }

    public override func rightMouseDown(with event: NSEvent) {
        claimFocusFromUserClick()
        super.rightMouseDown(with: event)
    }

    public override func performKeyEquivalent(with event: NSEvent) -> Bool {
        guard hasUserClickedInside,
              event.type == .keyDown,
              let command = QuickLookEditingCommands.command(
                  forCharactersIgnoringModifiers: event.charactersIgnoringModifiers,
                  modifierFlags: event.modifierFlags.rawValue
              ) else {
            return super.performKeyEquivalent(with: event)
        }

        switch command {
        case .selectAll:
            selectAll(nil)
            return true
        case .copy:
            if let onCopyShortcut, onCopyShortcut() {
                return true
            }
        }
        return super.performKeyEquivalent(with: event)
    }

    private func claimFocusFromUserClick() {
        hasUserClickedInside = true
        window?.makeFirstResponder(self)
    }
}

@MainActor
public final class FocusSafeTextView: NSTextView {
    public var hasUserClickedInside = false

    public override var acceptsFirstResponder: Bool {
        assert(QuickLookFirstResponderPolicy.claimsFirstResponderOnLoad == false)
        return hasUserClickedInside
    }

    public override func mouseDown(with event: NSEvent) {
        hasUserClickedInside = true
        window?.makeFirstResponder(self)
        super.mouseDown(with: event)
    }

    public override func rightMouseDown(with event: NSEvent) {
        hasUserClickedInside = true
        window?.makeFirstResponder(self)
        super.rightMouseDown(with: event)
    }

    public override func performKeyEquivalent(with event: NSEvent) -> Bool {
        guard hasUserClickedInside,
              event.type == .keyDown,
              let command = QuickLookEditingCommands.command(
                  forCharactersIgnoringModifiers: event.charactersIgnoringModifiers,
                  modifierFlags: event.modifierFlags.rawValue
              ) else {
            return super.performKeyEquivalent(with: event)
        }

        switch command {
        case .selectAll:
            selectAll(nil)
            return true
        case .copy:
            copy(nil)
            return true
        }
    }
}

@MainActor
public final class TruncationBannerView: NSView {
    private let iconView = NSImageView()
    private let messageLabel = NSTextField(labelWithString: "")
    private let separator = NSBox()

    public override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        translatesAutoresizingMaskIntoConstraints = false
        wantsLayer = true
        clipsToBounds = true
        layer?.backgroundColor = NSColor.systemOrange.withAlphaComponent(0.11).cgColor

        iconView.translatesAutoresizingMaskIntoConstraints = false
        iconView.image = NSImage(
            systemSymbolName: "exclamationmark.triangle.fill",
            accessibilityDescription: nil
        )
        iconView.contentTintColor = .systemOrange

        messageLabel.translatesAutoresizingMaskIntoConstraints = false
        messageLabel.font = NSFont.systemFont(ofSize: 11, weight: .medium)
        messageLabel.textColor = .labelColor
        messageLabel.lineBreakMode = .byTruncatingMiddle

        separator.translatesAutoresizingMaskIntoConstraints = false
        separator.boxType = .separator

        addSubview(iconView)
        addSubview(messageLabel)
        addSubview(separator)

        let preferredHeight = heightAnchor.constraint(equalToConstant: 28)
        preferredHeight.priority = .defaultHigh

        NSLayoutConstraint.activate([
            preferredHeight,
            iconView.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 12),
            iconView.centerYAnchor.constraint(equalTo: centerYAnchor),
            iconView.widthAnchor.constraint(equalToConstant: 13),
            iconView.heightAnchor.constraint(equalToConstant: 13),

            messageLabel.leadingAnchor.constraint(equalTo: iconView.trailingAnchor, constant: 6),
            messageLabel.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -12),
            messageLabel.centerYAnchor.constraint(equalTo: centerYAnchor),

            separator.leadingAnchor.constraint(equalTo: leadingAnchor),
            separator.trailingAnchor.constraint(equalTo: trailingAnchor),
            separator.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    public func configure(displayedBytes: Int, totalBytes: Int64) {
        let formatter = ByteCountFormatter()
        formatter.countStyle = .file
        let shown = formatter.string(fromByteCount: Int64(displayedBytes))
        let total = formatter.string(fromByteCount: totalBytes)
        messageLabel.stringValue = String(
            format: NSLocalizedString(
                "Large file — previewing the first %@ of %@",
                comment: "Truncated large file banner"
            ),
            shown,
            total
        )
    }

    public func configure(customMessage: String) {
        messageLabel.stringValue = customMessage
    }
}

@MainActor
public final class PreviewHeaderBarView: NSView {
    private let badgeContainer = NSView()
    private let badgeLabel = NSTextField(labelWithString: "")
    private let titleLabel = NSTextField(labelWithString: "")
    private let subtitleLabel = NSTextField(labelWithString: "")
    public let trailingStack = NSStackView()
    private let separator = NSBox()

    public override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        translatesAutoresizingMaskIntoConstraints = false
        wantsLayer = true

        badgeContainer.translatesAutoresizingMaskIntoConstraints = false
        badgeContainer.wantsLayer = true
        badgeContainer.layer?.cornerRadius = 5
        badgeContainer.layer?.backgroundColor = NSColor.controlAccentColor.withAlphaComponent(0.14).cgColor

        badgeLabel.translatesAutoresizingMaskIntoConstraints = false
        badgeLabel.font = NSFont.systemFont(ofSize: 10, weight: .bold)
        badgeLabel.textColor = .controlAccentColor

        badgeContainer.addSubview(badgeLabel)

        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        titleLabel.font = NSFont.systemFont(ofSize: 13, weight: .semibold)
        titleLabel.lineBreakMode = .byTruncatingMiddle
        titleLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        subtitleLabel.translatesAutoresizingMaskIntoConstraints = false
        subtitleLabel.font = NSFont.systemFont(ofSize: 11)
        subtitleLabel.textColor = .secondaryLabelColor
        subtitleLabel.lineBreakMode = .byTruncatingTail
        subtitleLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        let textStack = NSStackView(views: [titleLabel, subtitleLabel])
        textStack.translatesAutoresizingMaskIntoConstraints = false
        textStack.orientation = .vertical
        textStack.alignment = .leading
        textStack.spacing = 1

        trailingStack.translatesAutoresizingMaskIntoConstraints = false
        trailingStack.orientation = .horizontal
        trailingStack.alignment = .centerY
        trailingStack.spacing = 6

        separator.translatesAutoresizingMaskIntoConstraints = false
        separator.boxType = .separator

        addSubview(badgeContainer)
        addSubview(textStack)
        addSubview(trailingStack)
        addSubview(separator)

        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: 46),

            badgeLabel.leadingAnchor.constraint(equalTo: badgeContainer.leadingAnchor, constant: 7),
            badgeLabel.trailingAnchor.constraint(equalTo: badgeContainer.trailingAnchor, constant: -7),
            badgeLabel.topAnchor.constraint(equalTo: badgeContainer.topAnchor, constant: 3),
            badgeLabel.bottomAnchor.constraint(equalTo: badgeContainer.bottomAnchor, constant: -3),

            badgeContainer.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 12),
            badgeContainer.centerYAnchor.constraint(equalTo: centerYAnchor),

            textStack.leadingAnchor.constraint(equalTo: badgeContainer.trailingAnchor, constant: 9),
            textStack.centerYAnchor.constraint(equalTo: centerYAnchor),
            textStack.trailingAnchor.constraint(lessThanOrEqualTo: trailingStack.leadingAnchor, constant: -8),

            trailingStack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -12),
            trailingStack.centerYAnchor.constraint(equalTo: centerYAnchor),

            separator.leadingAnchor.constraint(equalTo: leadingAnchor),
            separator.trailingAnchor.constraint(equalTo: trailingAnchor),
            separator.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    public func configure(badge: String, title: String, subtitle: String, palette: ResolvedThemePalette? = nil) {
        badgeLabel.stringValue = badge
        titleLabel.stringValue = title
        subtitleLabel.stringValue = subtitle
        if let palette {
            titleLabel.textColor = palette.text
            subtitleLabel.textColor = palette.secondaryText
            badgeLabel.textColor = palette.link
            badgeContainer.layer?.backgroundColor = palette.link.withAlphaComponent(0.14).cgColor
        }
    }
}
