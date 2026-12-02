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
            format: PreviewPreferencesStore.localizedCore(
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
    private var currentPalette: ResolvedThemePalette?

    public override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        translatesAutoresizingMaskIntoConstraints = false
        wantsLayer = true

        badgeContainer.translatesAutoresizingMaskIntoConstraints = false
        badgeContainer.wantsLayer = true
        badgeContainer.layer?.cornerRadius = 4
        badgeContainer.layer?.backgroundColor = NSColor.quaternaryLabelColor.cgColor
        badgeContainer.setContentCompressionResistancePriority(.required, for: .horizontal)
        badgeContainer.setContentHuggingPriority(.required, for: .horizontal)

        badgeLabel.translatesAutoresizingMaskIntoConstraints = false
        badgeLabel.font = NSFont.monospacedSystemFont(ofSize: 10, weight: .semibold)
        badgeLabel.textColor = .secondaryLabelColor
        badgeLabel.setContentCompressionResistancePriority(.required, for: .horizontal)
        badgeLabel.setContentHuggingPriority(.required, for: .horizontal)

        badgeContainer.addSubview(badgeLabel)

        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        titleLabel.font = NSFont.systemFont(ofSize: 13, weight: .semibold)
        titleLabel.lineBreakMode = .byTruncatingMiddle
        titleLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        let titleRow = NSStackView(views: [titleLabel, badgeContainer])
        titleRow.translatesAutoresizingMaskIntoConstraints = false
        titleRow.orientation = .horizontal
        titleRow.alignment = .centerY
        titleRow.spacing = 7
        titleRow.detachesHiddenViews = true

        subtitleLabel.translatesAutoresizingMaskIntoConstraints = false
        subtitleLabel.font = NSFont.systemFont(ofSize: 11)
        subtitleLabel.textColor = .secondaryLabelColor
        subtitleLabel.lineBreakMode = .byTruncatingTail
        subtitleLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        let textStack = NSStackView(views: [titleRow, subtitleLabel])
        textStack.translatesAutoresizingMaskIntoConstraints = false
        textStack.orientation = .vertical
        textStack.alignment = .leading
        textStack.spacing = 1

        trailingStack.translatesAutoresizingMaskIntoConstraints = false
        trailingStack.orientation = .horizontal
        trailingStack.alignment = .centerY
        trailingStack.spacing = 6
        trailingStack.setContentCompressionResistancePriority(.required, for: .horizontal)
        trailingStack.setContentHuggingPriority(.required, for: .horizontal)

        separator.translatesAutoresizingMaskIntoConstraints = false
        separator.boxType = .separator

        addSubview(textStack)
        addSubview(trailingStack)
        addSubview(separator)

        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: 46),

            badgeLabel.leadingAnchor.constraint(equalTo: badgeContainer.leadingAnchor, constant: 6),
            badgeLabel.trailingAnchor.constraint(equalTo: badgeContainer.trailingAnchor, constant: -6),
            badgeLabel.topAnchor.constraint(equalTo: badgeContainer.topAnchor, constant: 2),
            badgeLabel.bottomAnchor.constraint(equalTo: badgeContainer.bottomAnchor, constant: -2),

            textStack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 14),
            textStack.centerYAnchor.constraint(equalTo: centerYAnchor),
            textStack.trailingAnchor.constraint(lessThanOrEqualTo: trailingStack.leadingAnchor, constant: -12),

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

    public override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        guard currentPalette == nil else { return }
        effectiveAppearance.performAsCurrentDrawingAppearance {
            badgeContainer.layer?.backgroundColor = NSColor.quaternaryLabelColor.cgColor
        }
    }

    public func configure(badge: String, title: String, subtitle: String, palette: ResolvedThemePalette? = nil) {
        currentPalette = palette
        badgeLabel.stringValue = badge
        badgeContainer.isHidden = badge.isEmpty
        titleLabel.stringValue = title
        subtitleLabel.stringValue = subtitle
        if let palette {
            titleLabel.textColor = palette.text
            subtitleLabel.textColor = palette.secondaryText
            badgeLabel.textColor = palette.secondaryText
            badgeContainer.layer?.backgroundColor = palette.separator.cgColor
        } else {
            titleLabel.textColor = .labelColor
            subtitleLabel.textColor = .secondaryLabelColor
            badgeLabel.textColor = .secondaryLabelColor
            effectiveAppearance.performAsCurrentDrawingAppearance {
                badgeContainer.layer?.backgroundColor = NSColor.quaternaryLabelColor.cgColor
            }
        }
    }
}
