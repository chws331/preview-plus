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
}
