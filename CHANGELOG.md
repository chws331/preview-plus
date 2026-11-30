# Changelog

All notable changes to **Preview Plus** will be documented in this file.

## [0.0.2] – 2026-11-30

### Fixed
- **Source Code Quick Look (`CodeQuickLook`):** Clipped `LineNumberRulerView` to its gutter bounds (`clipsToBounds = true` and `bounds.intersection(rect)`) so macOS 14+ unclipped dirty-rect drawing no longer paints over the header bar and Swift/source code body.
- **Source Code Quick Look (`CodeQuickLook`):** Initialized `FocusSafeTextView` directly with TextKit 1 (`NSTextStorage` + `NSLayoutManager` + `NSTextContainer`) to avoid mid-draw TextKit 2 → TextKit 1 teardown, and fixed word-wrap layout sizing so wrapped code never collapses to zero width.
- **Source Code Quick Look (`CodeQuickLook`):** Fixed off-by-one header line count for files ending with a trailing newline (`\n`).
- **PreviewCore (`TruncationBannerView`):** Lowered internal `28pt` height constraint priority to `.defaultHigh` and enabled `clipsToBounds` to eliminate Auto Layout constraint conflicts when the banner is collapsed.
- **Host App (`Preview Plus.app`):** Implemented `QLPreviewPanelController` on `AppDelegate` and `SamplePreviewController` for proper in-app Spacebar sample preview control.

## [0.0.1] – 2026-11-30 – Initial Quick Look Release

### Added
- Brand-new ultra-lightweight macOS Quick Look utility architecture (`PreviewCore.framework` + `Preview Plus.app` + 4 isolated `.appex` extensions).
- **Archive & Folder Quick Look (`ArchiveFolderQuickLook`):** Native AppKit `NSOutlineView` preview for folders and `ZIP`, `RAR`, `7z`, `TAR`, `GZ`, `BZ2`, `XZ` archives using macOS `libarchive`.
- **Markdown Quick Look (`MarkdownQuickLook`):** Isolated `WKWebView` preview with GFM tables, footnotes, syntax highlighting, KaTeX math, Mermaid/Pele diagrams, and relative local asset support.
- **Source Code Quick Look (`CodeQuickLook`):** 100% AppKit `NSTextView` with line-number gutter, native Swift tokenizer highlighting, and theme synchronization.
- **Data Quick Look (`DataQuickLook`):** 100% AppKit lazy outline viewer for JSON/JSONC/JSONL/Plist, sticky-header table viewer for CSV/TSV, and read-only SQLite inspector via `libsqlite3`.
- **Host App (`Preview Plus.app`):** Extension onboarding, System Settings deep-link, Spacebar sample preview tester, per-format preferences, Ignore List extension filtering, and theme customization.
