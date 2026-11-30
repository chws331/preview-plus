//
//  QuickLookFirstResponderPolicy.swift
//  PreviewCore
//

import Foundation

/// Whether a Quick Look preview may pull keyboard focus to itself when its
/// content finishes loading. It must not — the host (Finder, QuickLookUIService)
/// owns arrow-key file navigation and spacebar panel toggling.
public enum QuickLookFirstResponderPolicy {
    public static let rationale = """
    The Quick Look host owns keyboard navigation; claiming first responder \
    on load breaks arrow-key file navigation.
    """

    public static let claimsFirstResponderOnLoad = false
}
