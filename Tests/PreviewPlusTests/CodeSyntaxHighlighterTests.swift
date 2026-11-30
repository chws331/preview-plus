//
//  CodeSyntaxHighlighterTests.swift
//  PreviewPlusTests
//

import AppKit
import PreviewCore
import Testing

@Suite("Code Syntax Highlighter")
struct CodeSyntaxHighlighterTests {
    @Test("Resolves descriptors for extensions and special filenames")
    func catalogLookups() {
        #expect(CodeLanguageCatalog.descriptor(for: URL(fileURLWithPath: "/tmp/Dockerfile")).id == "dockerfile")
        #expect(CodeLanguageCatalog.descriptor(for: URL(fileURLWithPath: "/tmp/.env.production")).id == "dotenv")
        #expect(CodeLanguageCatalog.descriptor(for: URL(fileURLWithPath: "/tmp/main.swift")).badge == "SWIFT")
        #expect(CodeLanguageCatalog.descriptor(for: URL(fileURLWithPath: "/tmp/script.py")).family == .scriptHash)
    }

    @Test("Highlights Swift, YAML, Diff, and Log sources into attributed strings")
    func highlightsMultipleLanguages() {
        let palette = ThemeColorsSetting().resolvedPalette(for: .light)

        let swiftSource = """
        // Greeting
        struct Hello: Sendable {
            let count = 42
            let text = "world"
        }
        """
        let swiftResult = CodeSyntaxHighlighter.highlight(
            source: swiftSource,
            descriptor: CodeLanguageCatalog.descriptor(forLanguageID: "swift"),
            palette: palette,
            fontSize: 13,
            tabWidth: 4
        )
        #expect(swiftResult.lineCount == 5)
        #expect(swiftResult.attributedString.string == swiftSource)

        let diffSource = """
        @@ -1,2 +1,2 @@
        -old line
        +new line
        """
        let diffResult = CodeSyntaxHighlighter.highlight(
            source: diffSource,
            descriptor: CodeLanguageCatalog.descriptor(forLanguageID: "diff"),
            palette: palette,
            fontSize: 13,
            tabWidth: 4
        )
        #expect(diffResult.lineCount == 3)

        let logSource = "2026-11-30T10:00:00Z ERROR Disk full\n2026-11-30T10:00:01Z INFO Recovered"
        let logResult = CodeSyntaxHighlighter.highlight(
            source: logSource,
            descriptor: CodeLanguageCatalog.descriptor(forLanguageID: "log"),
            palette: palette,
            fontSize: 13,
            tabWidth: 4
        )
        #expect(logResult.lineCount == 2)
    }
}
