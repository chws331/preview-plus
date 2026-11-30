# Preview Plus

**Preview Plus** is an ultra-lightweight, high-speed macOS Quick Look utility built around four focused Quick Look extensions backed by a single shared dynamic framework (`PreviewCore.framework`).

## Architecture

| Target | Bundle ID | Rendering | Purpose |
| :--- | :--- | :--- | :--- |
| `Preview Plus.app` | `app.previewplus` | SwiftUI + AppKit | Extension onboarding, System Settings deep-link, sample tester, and shared preferences |
| `PreviewCore.framework` | `app.previewplus.core` | Shared Framework | App Group preferences, focus-safe AppKit controls, bounded file reader, folder/archive engine |
| `ArchiveFolderQuickLook.appex` | `app.previewplus.archive` | AppKit (`NSOutlineView`) | Folders & `ZIP`, `RAR`, `7z`, `TAR`, `GZ`, `BZ2`, `XZ` via `/usr/lib/libarchive.2.dylib` |
| `MarkdownQuickLook.appex` | `app.previewplus.markdown` | `WKWebView` | `.md`, `.markdown`, `.mdx` with KaTeX, Highlight.js, and Pele diagrams |
| `CodeQuickLook.appex` | `app.previewplus.code` | AppKit (`NSTextView`) | Source code, config files (`Dockerfile`, `.env`, `YAML`, `TOML`), and logs |
| `DataQuickLook.appex` | `app.previewplus.data` | AppKit (`NSOutlineView` / `NSTableView`) | `JSON`/`JSONC`/`JSONL`, `Plist`, `CSV`/`TSV`, and read-only `SQLite` via `/usr/lib/libsqlite3.dylib` |

## Requirements

- macOS 15.0+
- Xcode 16+ / Swift 6.0+

## Build & Test

```bash
# Release build
xcodebuild -project PreviewPlus.xcodeproj -scheme PreviewPlus -configuration Release -derivedDataPath build/DerivedData build

# Unit tests (Swift Testing)
xcodebuild -project PreviewPlus.xcodeproj -scheme PreviewPlus -configuration Debug -derivedDataPath build/DerivedData test

# Bundle size & architecture verification
bash scripts/check-bundle-metrics.sh "build/DerivedData/Build/Products/Release/Preview Plus.app"
```
