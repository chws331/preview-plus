import Foundation

/// Reserves space at the bottom of the preview so the floating copy
/// button never covers the document's own content.
nonisolated enum CopyButtonClearance {
    /// Returns a `<style>` block reserving `vertical` points at the bottom
    /// of `<body>`, or an empty string when `vertical <= 0`.
    static func styleBlock(vertical: Int) -> String {
        guard vertical > 0 else { return "" }
        return """
        <style>
        html body {
            padding-bottom: calc(\(vertical)px + env(safe-area-inset-bottom));
        }
        </style>
        """
    }
}
