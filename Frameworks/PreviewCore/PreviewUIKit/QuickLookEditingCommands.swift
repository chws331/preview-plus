//
//  QuickLookEditingCommands.swift
//  PreviewCore
//

import Foundation

/// Editing key equivalents the Quick Look preview must claim itself.
public enum QuickLookEditingCommands {
    public enum Command: Equatable, Sendable {
        case selectAll
        case copy
    }

    public static let commandKeyMask: UInt = 1 << 20
    public static let capsLockKeyMask: UInt = 1 << 16
    public static let deviceIndependentModifierMask: UInt = 0xFFFF_0000

    public static func command(
        forCharactersIgnoringModifiers characters: String?,
        modifierFlags: UInt
    ) -> Command? {
        let modifiers = modifierFlags
            & deviceIndependentModifierMask
            & ~capsLockKeyMask
        guard modifiers == commandKeyMask else { return nil }

        switch characters?.lowercased() {
        case "a":
            return .selectAll
        case "c":
            return .copy
        default:
            return nil
        }
    }
}
