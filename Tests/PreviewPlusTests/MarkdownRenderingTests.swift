//
//  MarkdownRenderingTests.swift
//  PreviewPlusTests
//

import Foundation
import JavaScriptCore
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
        #expect(rendered.html.contains(#"http-equiv="Content-Security-Policy""#))
        #expect(!rendered.articleHTML.contains(#"data-mm-act="popup""#))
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
            reader: InlineLocalAssets.boundedFileReader()
        )
        #expect(rewrite.attachments.count == 1)
        let dataHTML = InlineLocalAssets.dataURLHTML(from: rewrite)
        #expect(dataHTML.contains("data:image/png;base64,"))
    }

    @Test("Blocks symlink escape outside document directory and enforces byte cap")
    func inlineLocalAssetsSecurityAndLimits() throws {
        let rootDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("PreviewPlusSymlinkTest-\(UUID().uuidString)")
        let docDir = rootDir.appendingPathComponent("docs")
        let outsideDir = rootDir.appendingPathComponent("secrets")
        try FileManager.default.createDirectory(at: docDir, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: outsideDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: rootDir) }

        let secretFile = outsideDir.appendingPathComponent("secret.txt")
        try Data("TOP_SECRET".utf8).write(to: secretFile)
        let symlinkURL = docDir.appendingPathComponent("leak.txt")
        try FileManager.default.createSymbolicLink(at: symlinkURL, withDestinationURL: secretFile)

        let pngBase64 = "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII="
        let pngData = Data(base64Encoded: pngBase64)!
        try pngData.write(to: docDir.appendingPathComponent("ok.png"))

        let html = #"<img src="leak.txt"><img src="ok.png"><img src="ok.png">"#
        let rewrite = InlineLocalAssets.rewriteRelativeImages(
            html: html,
            baseDirectory: docDir,
            reader: InlineLocalAssets.boundedFileReader(perImageByteCap: 1024)
        )
        #expect(rewrite.attachments.count == 1)
        let dataHTML = InlineLocalAssets.dataURLHTML(from: rewrite)
        #expect(!dataHTML.contains("TOP_SECRET"))
        #expect(dataHTML.contains(#"<img src="leak.txt">"#))

        let cappedRewrite = InlineLocalAssets.rewriteRelativeImages(
            html: #"<img src="ok.png">"#,
            baseDirectory: docDir,
            reader: InlineLocalAssets.boundedFileReader(perImageByteCap: 8)
        )
        #expect(cappedRewrite.attachments.isEmpty)
    }

    @Test("Highlight preprocessor skips documents without == and renders ==highlighted== spans")
    func highlightFastPathAndMark() {
        let noMark = "let x = 1 + 2\n[link](https://example.com?a=b)"
        #expect(MarkdownHighlightSource.preparing(noMark) == noMark)

        let withMark = "This is ==highlighted== text."
        let rendered = MarkdownHTML.render(markdown: withMark)
        #expect(rendered.articleHTML.contains(#"<mark class="md-highlight">highlighted</mark>"#))
    }

    @Test("Emits syntactically valid host bridge JavaScript")
    func hostBridgeJavaScriptSyntaxIsValid() throws {
        let script = MarkdownHTML.hostBridgeScript
            .replacingOccurrences(of: "<script>", with: "")
            .replacingOccurrences(of: "</script>", with: "")
        let context = try #require(JSContext())
        var jsError: String?
        context.exceptionHandler = { _, exception in
            jsError = exception?.toString()
        }
        context.setObject(script, forKeyedSubscript: "__bridgeSource" as NSString)
        _ = context.evaluateScript("new Function(__bridgeSource)")
        #expect(jsError == nil, "Invalid hostBridgeScript JS syntax: \(jsError ?? "")")
    }
}
