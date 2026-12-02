# Preview Plus Markdown Sample

Fast, isolated `WKWebView` Quick Look preview with **GFM**, math, and diagrams.

| Extension | Engine | Purpose |
| :--- | :--- | :--- |
| ArchiveFolder | AppKit + `libarchive` | Folders & Archives |
| Markdown | `WKWebView` | GFM + KaTeX + Diagrams |
| Code | AppKit `NSTextView` | Source & Config |
| Data | AppKit + `libsqlite3` | JSON, Plist, TSV, SQLite |

$$
E = mc^2 \quad\text{and}\quad \sum_{i=1}^{n} i = \frac{n(n+1)}{2}
$$

```swift
struct PreviewSample: Sendable {
    let name = "Preview Plus"
    let version = "0.0.1"
}
```

```mermaid
flowchart LR
    Finder[Finder Spacebar] --> QL[Quick Look Host]
    QL --> AppKit[Native AppKit Extensions]
    QL --> MD[Isolated Markdown WebView]
```
