# Changelog

All notable changes to **Preview Plus** will be documented in this file.

## [0.0.4] – 2026-12-03

### Added
- **Markdown Quick Look (`MarkdownQuickLook`):** Added standalone Mermaid (`.mmd`, `.mermaid`) and Jupyter Notebook (`.ipynb`) preview rendering (`NotebookHTMLRenderer`) alongside Markdown.
- **Quick Look Format Coverage (`ArchiveFolderQuickLook`, `CodeQuickLook`, `DataQuickLook`):** Expanded archive (`.apk`, `.lzma`, `.lz`, `.lzh`), source code (modern languages, shaders, build/config files, `.entitlements`, subtitles), and structured data (`.stringsdict`, `.psv`/`.dsv`, `.mobileprovision`/`.provisionprofile`, additional SQLite/JSON extensions) support.
- **PreviewCore & Host App (`PreviewCore.framework`, `Preview Plus.app`):** Added shared `PreviewSharedUI.swift` helpers and split `CodeSettingsView` and `DataSettingsView`.

### Changed
- **Appearance Settings:** Removed custom Theme presets and color overrides (`ThemePreset`, `ThemeColorsSetting`, `ThemeSettingsView`, `ThemePresetCard`), retaining Appearance Mode (`Automatic` / `Light` / `Dark`) only.
- **Markdown Bridge & UTI Declarations:** Simplified `MarkdownHTML` host bridge with JSON-safe `<script id="md-article-source" type="application/json">` delivery, exported `app.previewplus.*` Markdown/Mermaid/Notebook UTIs in `HostApp/Info.plist` (without `CFBundleDocumentTypes`), and added third-party MDX/Jupyter UTIs (`com.mdxjs.mdx`, `org.jupyter.notebook`, `com.jupyter.notebook`).

### Fixed
- **Markdown Extension Matching:** Resolved `.mdown`, `.mkd`, `.mkdn`, `.mdwn`, `.mdtxt`, `.mdtext`, and `.mdx` falling back to plain-text Quick Look preview when legacy/third-party UTIs are present.
- **Quick Look Lifecycle & Styling:** Fixed `MarkdownQuickLook` `viewWillDisappear` copy-button state, automatic appearance sync on `didFinish`, Markdown table CJK `word-break: keep-all` selector (`table[data-source-line] :is(th, td)`), symlink/byte-cap checks in `InlineLocalAssets`, and concurrency/lifecycle bugs across extensions.

## [0.0.3] – 2026-12-02

### Changed
- **Host App (`Preview Plus.app`):** Redesigned all 6 Settings tabs using native macOS grouped `Form` (`formStyle(.grouped)`) sections with inline box descriptions.
- **Host App (`Preview Plus.app`):** Styled Settings sidebar and detail icons as macOS System Settings squircle SF Symbol badges with semantic role colors, optical scaling/centering calibration, and grouped sidebar sections (`System` → `Appearance` → `Formats`).
- **Host App (`Preview Plus.app`):** Kept the Settings sidebar permanently visible by removing the sidebar collapse button and `View > Hide Sidebar` menu command.
- **Host App (`Preview Plus.app`):** Updated app icon (`AppIcon.icon`) glass styling and loupe scale, and replaced the bundled `sample-table.csv` tester sample with `sample-table.tsv`.
- **Quick Look Extensions & Core:** Hardened Markdown, Source Code, Structured Data, and Folder/Archive rendering engines, added `QUICK_LOOK_EXTENSION` compilation flag, and expanded Swift Testing coverage.

### Added
- **PreviewCore (`PreviewCore.framework`):** Added English and Korean localization (`Localizable.strings`) and `BackgroundWork` cancellable background task helper (`CancellableBackgroundTask.swift`).

### Removed
- **Data Quick Look (`DataQuickLook`):** Removed `.csv` (`public.comma-separated-values-text`) Quick Look registration and classification so macOS's built-in CSV Quick Look handles `.csv` files natively; `.tsv` table preview remains supported.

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
