//
//  QuickLookPolicyTests.swift
//  PreviewPlusTests
//

import AppKit
import PreviewCore
import Testing

@Suite("Quick Look Focus & Editing Policies")
struct QuickLookPolicyTests {
    @Test("Never claims first responder on load")
    func firstResponderPolicy() {
        #expect(QuickLookFirstResponderPolicy.claimsFirstResponderOnLoad == false)
        #expect(!QuickLookFirstResponderPolicy.rationale.isEmpty)
    }

    @Test("Editing commands match only bare Command+A and Command+C")
    func editingCommands() {
        #expect(QuickLookEditingCommands.commandKeyMask == NSEvent.ModifierFlags.command.rawValue)
        #expect(QuickLookEditingCommands.command(
            forCharactersIgnoringModifiers: "a",
            modifierFlags: NSEvent.ModifierFlags.command.rawValue
        ) == .selectAll)
        #expect(QuickLookEditingCommands.command(
            forCharactersIgnoringModifiers: "C",
            modifierFlags: NSEvent.ModifierFlags.command.union(.capsLock).rawValue
        ) == .copy)
        #expect(QuickLookEditingCommands.command(
            forCharactersIgnoringModifiers: "c",
            modifierFlags: NSEvent.ModifierFlags.command.union(.shift).rawValue
        ) == nil)
        #expect(QuickLookEditingCommands.command(
            forCharactersIgnoringModifiers: "x",
            modifierFlags: NSEvent.ModifierFlags.command.rawValue
        ) == nil)
    }

    @Test("TextKit 1 FocusSafeTextView and collapsible TruncationBannerView policies hold")
    @MainActor
    func textKit1AndTruncationBannerLayout() {
        let storage = NSTextStorage()
        let layoutManager = NSLayoutManager()
        storage.addLayoutManager(layoutManager)
        let container = NSTextContainer(
            containerSize: NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        )
        layoutManager.addTextContainer(container)

        let textView = FocusSafeTextView(frame: .zero, textContainer: container)
        #expect(textView.layoutManager === layoutManager)
        #expect(textView.textLayoutManager == nil)
        #expect(textView.acceptsFirstResponder == false)

        let host = NSView(frame: NSRect(x: 0, y: 0, width: 400, height: 200))
        let banner = TruncationBannerView(frame: .zero)
        #expect(banner.clipsToBounds == true)

        let preferredHeight = banner.constraints.first {
            $0.firstAttribute == .height && $0.constant == 28
        }
        #expect(preferredHeight != nil)
        #expect((preferredHeight?.priority ?? .required) < .required)

        host.addSubview(banner)
        NSLayoutConstraint.activate([
            banner.topAnchor.constraint(equalTo: host.topAnchor),
            banner.leadingAnchor.constraint(equalTo: host.leadingAnchor),
            banner.trailingAnchor.constraint(equalTo: host.trailingAnchor),
        ])
        banner.setBannerVisible(false)
        host.layoutSubtreeIfNeeded()
        #expect(banner.frame.height == 0)

        banner.setBannerVisible(true)
        host.layoutSubtreeIfNeeded()
        #expect(banner.frame.height == 28)
    }
}
