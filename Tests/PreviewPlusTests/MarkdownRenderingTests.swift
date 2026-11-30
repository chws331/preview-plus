//
//  MarkdownRenderingTests.swift
//  PreviewPlusTests
//

import Foundation
import PreviewCore
import Testing

@Suite("Markdown Rendering Pipeline")
struct MarkdownRenderingTests {
    @Test("Renders GFM tables, code fences, math, mermaid, and theme overrides")
    func rendersMarkdownHTML() {
        let md = """
        # Title

        | Col1 | Col2 |
        | :--- | :--- |
        | A | B |

        $x^2 + y^2 = z^2$

        ```swift
        let x = 1
        ```

        ```mermaid
        flowchart LR
            A --> B
        ```
        """
        let overrides = PreviewThemeOverrides(
            lightPageBackground: "#FFFFFF",
            darkPageBackground: "#1C1C1C"
        )
        let rendered = MarkdownHTML.render(
            markdown: md,
            allowsScroll: true,
            vendorLoading: .inline,
            colorScheme: .dark,
            themeOverrides: overrides,
            documentFont: .system,
            readerLayout: ReaderLayoutSetting(),
            strictLineBreaks: false,
            textAlignment: .automatic
        )

        #expect(rendered.containsMath)
        #expect(rendered.containsMermaid)
        #expect(rendered.articleHTML.contains("hljs-keyword"))
        #expect(rendered.html.contains("data-mdp-color-scheme=\"dark\""))
        #expect(rendered.html.contains("--mdp-page-bg: #1C1C1C"))
        #expect(rendered.articleHTML.contains("<table "))
    }

    @Test("Applies CopyButtonClearance and InlineLocalAssets")
    func copyButtonAndInlineAssets() throws {
        let html = "<html><head><title>Test</title></head><body><img src=\"pic.png\"></body></html>"
        let cleared = CopyButtonClearance.applying(to: html, vertical: 44)
        #expect(cleared.contains("padding-bottom"))

        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("PreviewPlusImgTest-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        // Minimal 1x1 PNG
        let pngBase64 = "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII="
        let pngData = Data(base64Encoded: pngBase64)!
        try pngData.write(to: tempDir.appendingPathComponent("pic.png"))

        let rewrite = InlineLocalAssets.rewriteRelativeImages(
            html: cleared,
            baseDirectory: tempDir,
            reader: { try Data(contentsOf: $0) }
        )
        #expect(rewrite.attachments.count == 1)
        let dataHTML = InlineLocalAssets.dataURLHTML(from: rewrite)
        #expect(dataHTML.contains("data:image/png;base64,"))
    }
}
