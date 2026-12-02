//
//  MarkdownRenderingTests.swift
//  PreviewPlusTests
//

import Foundation
import JavaScriptCore
import PreviewCore
import Testing
import UniformTypeIdentifiers

@Suite("Markdown Rendering Pipeline")
struct MarkdownRenderingTests {
    @Test("Renders GFM tables, code fences, math, mermaid, bottom clearance, and appearance mode")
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

        ~~~markdown
        [^in-fence]: ignored inside code fence
        ~~~

        Body ref[^1]

        [^1]: Real footnote with `</script>`
        """
        let rendered = MarkdownHTML.render(
            markdown: md,
            allowsScroll: true,
            colorScheme: .dark,
            documentFont: .system,
            readerLayout: ReaderLayoutSetting(),
            strictLineBreaks: false,
            textAlignment: .automatic,
            bottomClearance: 44
        )

        #expect(rendered.containsMath)
        #expect(rendered.containsMermaid)
        #expect(rendered.articleHTML.contains("hljs-keyword"))
        #expect(rendered.html.contains("data-mdp-color-scheme=\"dark\""))
        #expect(rendered.html.contains("padding-bottom: calc(44px + env(safe-area-inset-bottom))"))
        #expect(rendered.html.contains(#"<script id="md-article-source" type="application/json">"#))
        #expect(!rendered.html.contains(#"</template>"#))
        #expect(rendered.articleHTML.contains("<table "))
        #expect(rendered.articleHTML.contains("Real footnote"))
        #expect(rendered.articleHTML.contains("^in-fence"))
        #expect(rendered.articleHTML.contains("ignored inside code fence"))
        #expect(!rendered.articleHTML.contains(#"id="fn-2""#))
        #expect(rendered.html.contains(#"http-equiv="Content-Security-Policy""#))
        #expect(!rendered.articleHTML.contains(#"data-mm-act="popup""#))
    }

    @Test("Applies CopyButtonClearance and InlineLocalAssets")
    func copyButtonAndInlineAssets() throws {
        let clearanceCSS = CopyButtonClearance.styleBlock(vertical: 44)
        #expect(clearanceCSS.contains("padding-bottom"))
        #expect(CopyButtonClearance.styleBlock(vertical: 0).isEmpty)

        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("PreviewPlusImgTest-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        // Minimal 1x1 PNG
        let pngBase64 = "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII="
        let pngData = Data(base64Encoded: pngBase64)!
        try pngData.write(to: tempDir.appendingPathComponent("pic.png"))

        let html = #"<img src="pic.png?v=1#frag">"#
        let inlined = InlineLocalAssets.inliningRelativeImages(
            in: html,
            baseDirectory: tempDir,
            reader: InlineLocalAssets.boundedFileReader()
        )
        #expect(inlined.contains("data:image/png;base64,"))
    }

    @Test("Blocks symlink escape outside document directory and enforces byte cap and image validation")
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

        // Disguised non-image inside docDir must also be rejected
        try Data("NOT_A_PNG".utf8).write(to: docDir.appendingPathComponent("fake.png"))

        let pngBase64 = "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII="
        let pngData = Data(base64Encoded: pngBase64)!
        try pngData.write(to: docDir.appendingPathComponent("ok.png"))

        let html = #"<img src="leak.txt"><img src="fake.png"><img src="ok.png">"#
        let inlined = InlineLocalAssets.inliningRelativeImages(
            in: html,
            baseDirectory: docDir,
            reader: InlineLocalAssets.boundedFileReader(perImageByteCap: 1024)
        )
        #expect(!inlined.contains("TOP_SECRET"))
        #expect(!inlined.contains("NOT_A_PNG"))
        #expect(inlined.contains(#"<img src="leak.txt">"#))
        #expect(inlined.contains(#"<img src="fake.png">"#))
        #expect(inlined.contains("data:image/png;base64,"))

        let capped = InlineLocalAssets.inliningRelativeImages(
            in: #"<img src="ok.png">"#,
            baseDirectory: docDir,
            reader: InlineLocalAssets.boundedFileReader(perImageByteCap: 8)
        )
        #expect(!capped.contains("data:image/png;base64,"))
    }

    @Test("Highlight preprocessor skips documents without == and renders ==highlighted== spans")
    func highlightFastPathAndMark() {
        let noMark = "let x = 1 + 2\n[link](https://example.com?a=b)"
        #expect(MarkdownHighlightSource.preparing(noMark) == noMark)

        let withMark = "This is ==highlighted== text."
        let rendered = MarkdownHTML.render(markdown: withMark)
        #expect(rendered.articleHTML.contains(#"<mark class="md-highlight">highlighted</mark>"#))

        let crlfFrontmatter = "---\r\ntitle: Test\r\n---\r\nParagraph after frontmatter\r\n"
        let fmRendered = MarkdownHTML.render(markdown: crlfFrontmatter)
        #expect(fmRendered.articleHTML.contains(#"data-source-start="4""#))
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

    @Test("Renders standalone Mermaid diagrams safely including backtick fences")
    func rendersStandaloneMermaidDocument() {
        let mmd = """
        flowchart TD
            A["```quoted```"] --> B
        """
        let rendered = MarkdownHTML.renderMermaidDocument(
            source: mmd,
            allowsScroll: true,
            colorScheme: .light,
            documentFont: .system,
            readerLayout: ReaderLayoutSetting(),
            textAlignment: .automatic
        )
        #expect(rendered.containsMermaid)
        #expect(rendered.articleHTML.contains("mermaid-figure"))
        #expect(rendered.markdown == mmd)
        #expect(rendered.html.contains("--mm-max-height: calc(100vh - 96px)"))
    }

    @Test("Renders Jupyter Notebook cells, math, outputs, ANSI stripping, and sanitized SVG")
    func rendersJupyterNotebook() throws {
        let pngBase64 = "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII="
        let notebook: [String: Any] = [
            "nbformat": 4,
            "nbformat_minor": 5,
            "metadata": [
                "kernelspec": [
                    "display_name": "Python 3",
                    "language": "python"
                ]
            ],
            "cells": [
                [
                    "cell_type": "markdown",
                    "source": ["# Notebook Title\n", "$E = mc^2$\n", "![att](attachment:fig.png)"],
                    "attachments": [
                        "fig.png": [
                            "image/png": pngBase64
                        ]
                    ]
                ],
                [
                    "cell_type": "code",
                    "execution_count": 3,
                    "source": ["print('hi')\n"],
                    "outputs": [
                        [
                            "output_type": "stream",
                            "name": "stdout",
                            "text": ["\u{1B}[32mhi\u{1B}[0m\n"]
                        ],
                        [
                            "output_type": "display_data",
                            "data": [
                                "image/svg+xml": "<svg xmlns=\"http://www.w3.org/2000/svg\"><script>alert(1)</script></svg>",
                                "text/plain": "<Figure>"
                            ]
                        ],
                        [
                            "output_type": "execute_result",
                            "data": [
                                "text/html": "<table class=\"dataframe\"><tr><th>A</th></tr></table>"
                            ]
                        ],
                        [
                            "output_type": "error",
                            "ename": "ValueError",
                            "evalue": "bad",
                            "traceback": ["\u{1B}[31mValueError\u{1B}[0m: bad"]
                        ]
                    ]
                ]
            ]
        ]
        let data = try JSONSerialization.data(withJSONObject: notebook)
        let rendered = try NotebookHTMLRenderer.render(data: data, colorScheme: .dark)

        #expect(rendered.containsMath)
        #expect(rendered.articleHTML.contains("language-python"))
        #expect(rendered.articleHTML.contains("hljs-built_in") || rendered.containsCode)
        #expect(rendered.articleHTML.contains("Python 3"))
        #expect(rendered.articleHTML.contains("In [3]:"))
        #expect(rendered.articleHTML.contains("data:image/png;base64,\(pngBase64)"))
        #expect(rendered.articleHTML.contains("data:image/svg+xml;base64,"))
        #expect(!rendered.articleHTML.contains("<svg"))
        #expect(!rendered.articleHTML.contains("style=\""))
        #expect(rendered.articleHTML.contains("<table class=\"dataframe\">"))
        #expect(rendered.markdown == nil)
        #expect(rendered.articleHTML.contains(#"data-mdp-plain-output="1""#))
        #expect(rendered.articleHTML.contains("nb-stream-stdout"))
        #expect(!rendered.articleHTML.contains("\u{1B}[32m"))
        #expect(rendered.articleHTML.contains("ValueError: bad"))
    }

    @Test("Classifies third-party MDX and Jupyter Notebook UTIs")
    func classifiesThirdPartyMarkdownAndNotebookUTIs() throws {
        let genericURL = URL(fileURLWithPath: "/tmp/untitled")

        let mdxType = try #require(UTType("com.mdxjs.mdx"))
        #expect(
            PreviewTargetClassifier.classify(
                url: genericURL,
                isDirectory: false,
                isPackage: false,
                contentType: mdxType
            ) == .markdown
        )

        for notebookIdentifier in [
            "app.previewplus.jupyter-notebook",
            "org.jupyter.notebook",
            "com.jupyter.notebook"
        ] {
            let notebookType = try #require(UTType(notebookIdentifier))
            #expect(
                PreviewTargetClassifier.classify(
                    url: genericURL,
                    isDirectory: false,
                    isPackage: false,
                    contentType: notebookType
                ) == .jupyterNotebook
            )
        }
    }

    @Test("Stylesheet uses source-mapped table selector, vendor JS parses cleanly, and host app exports custom UTIs")
    func stylesheetAndVendorScriptSyntax() throws {
        #expect(MarkdownHTML.stylesheet.contains("table[data-source-line] :is(th, td)"))
        #expect(!MarkdownHTML.stylesheet.contains("[data-table-row]"))

        let context = try #require(JSContext())
        var jsError: String?
        context.exceptionHandler = { _, exception in
            jsError = exception?.toString()
        }

        for (name, script) in [
            ("mermaidInitWiring", MarkdownHTML.mermaidInitWiring),
            ("highlightAllBody", MarkdownHTML.highlightAllBody)
        ] {
            jsError = nil
            context.setObject(script, forKeyedSubscript: "__scriptSource" as NSString)
            _ = context.evaluateScript("new Function(__scriptSource)")
            #expect(jsError == nil, "Invalid \(name) JS syntax: \(jsError ?? "")")
        }

        let info = try #require(Bundle.main.infoDictionary)
        #expect(info["CFBundleDocumentTypes"] == nil)
        let exported = info["UTExportedTypeDeclarations"] as? [[String: Any]] ?? []
        let exportedIDs = Set(exported.compactMap { $0["UTTypeIdentifier"] as? String })
        let expectedIDs: Set<String> = [
            "app.previewplus.mdown",
            "app.previewplus.mkd",
            "app.previewplus.mkdn",
            "app.previewplus.mdwn",
            "app.previewplus.mdtxt",
            "app.previewplus.mdtext",
            "app.previewplus.mdx",
            "app.previewplus.mermaid",
            "app.previewplus.jupyter-notebook"
        ]
        #expect(expectedIDs.isSubset(of: exportedIDs))
    }
}
