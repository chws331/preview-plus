//
//  FocusSafeControls.swift
//  PreviewCore
//
//  AppKit controls that decline initial first-responder focus in Quick Look,
//  plus shared banner and header bar views.
//

import AppKit

@MainActor
private func handleFocusSafeKeyEquivalent(
    for view: NSView,
    hasUserClickedInside: Bool,
    event: NSEvent,
    onSelectAll: () -> Void,
    onCopy: () -> Bool
) -> Bool {
    guard hasUserClickedInside,
          view.window?.firstResponder === view,
          event.type == .keyDown,
          let command = QuickLookEditingCommands.command(
              forCharactersIgnoringModifiers: event.charactersIgnoringModifiers,
              modifierFlags: event.modifierFlags.rawValue
          ) else {
        return false
    }

    switch command {
    case .selectAll:
        onSelectAll()
        return true
    case .copy:
        return onCopy()
    }
}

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
        if handleFocusSafeKeyEquivalent(
            for: self,
            hasUserClickedInside: hasUserClickedInside,
            event: event,
            onSelectAll: { selectAll(nil) },
            onCopy: { onCopyShortcut?() ?? false }
        ) {
            return true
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
        if handleFocusSafeKeyEquivalent(
            for: self,
            hasUserClickedInside: hasUserClickedInside,
            event: event,
            onSelectAll: { selectAll(nil) },
            onCopy: { onCopyShortcut?() ?? false }
        ) {
            return true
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
        if handleFocusSafeKeyEquivalent(
            for: self,
            hasUserClickedInside: hasUserClickedInside,
            event: event,
            onSelectAll: { selectAll(nil) },
            onCopy: { copy(nil); return true }
        ) {
            return true
        }
        return super.performKeyEquivalent(with: event)
    }
}

@MainActor
public final class TruncationBannerView: NSView {
    private let iconView = NSImageView()
    private let messageLabel = NSTextField(labelWithString: "")
    private let separator = NSBox()
    private var collapsedHeightConstraint: NSLayoutConstraint!

    public override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        translatesAutoresizingMaskIntoConstraints = false
        wantsLayer = true
        clipsToBounds = true
        isHidden = true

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
        collapsedHeightConstraint = heightAnchor.constraint(equalToConstant: 0)

        NSLayoutConstraint.activate([
            preferredHeight,
            collapsedHeightConstraint,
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

        updateBackgroundColor()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    public override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateBackgroundColor()
    }

    private func updateBackgroundColor() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            layer?.backgroundColor = NSColor.systemOrange.withAlphaComponent(0.11).cgColor
        }
    }

    public func setBannerVisible(_ visible: Bool) {
        isHidden = !visible
        collapsedHeightConstraint.isActive = !visible
    }

    public func configure(displayedBytes: Int, totalBytes: Int64) {
        let shown = PreviewFormatting.binaryByteFormatter.string(fromByteCount: Int64(displayedBytes))
        let total = PreviewFormatting.binaryByteFormatter.string(fromByteCount: totalBytes)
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

    public override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        translatesAutoresizingMaskIntoConstraints = false
        wantsLayer = true

        badgeContainer.translatesAutoresizingMaskIntoConstraints = false
        badgeContainer.wantsLayer = true
        badgeContainer.layer?.cornerRadius = 4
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
        titleLabel.textColor = .labelColor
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

        updateLayerColors()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    public override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateLayerColors()
    }

    private func updateLayerColors() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            badgeContainer.layer?.backgroundColor = NSColor.quaternaryLabelColor.cgColor
        }
    }

    public func configure(badge: String, title: String, subtitle: String) {
        badgeLabel.stringValue = badge
        badgeContainer.isHidden = badge.isEmpty
        titleLabel.stringValue = title
        subtitleLabel.stringValue = subtitle
        updateLayerColors()
    }
}
