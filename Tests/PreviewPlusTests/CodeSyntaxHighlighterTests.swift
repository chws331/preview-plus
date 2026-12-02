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

    @Test("Handles trailing newlines in line count and highlights Swift tokens")
    func trailingNewlineLineCountAndSwiftTokens() {
        let palette = ThemeColorsSetting().resolvedPalette(for: .light)
        let swift = CodeLanguageCatalog.descriptor(forLanguageID: "swift")

        let trailingNewline = CodeSyntaxHighlighter.highlight(
            source: "let x = 1\nprint(x)\n",
            descriptor: swift,
            palette: palette,
            fontSize: 13,
            tabWidth: 4
        )
        #expect(trailingNewline.lineCount == 2)

        let singleNewline = CodeSyntaxHighlighter.highlight(
            source: "\n",
            descriptor: swift,
            palette: palette,
            fontSize: 13,
            tabWidth: 4
        )
        #expect(singleNewline.lineCount == 1)

        let empty = CodeSyntaxHighlighter.highlight(
            source: "",
            descriptor: swift,
            palette: palette,
            fontSize: 13,
            tabWidth: 4
        )
        #expect(empty.lineCount == 1)

        let sample = """
        // Comment
        struct Sample: Sendable {
            let name: String = "Preview Plus"
        }
        """
        let highlighted = CodeSyntaxHighlighter.highlight(
            source: sample,
            descriptor: swift,
            palette: palette,
            fontSize: 13,
            tabWidth: 4
        )
        let nsString = highlighted.attributedString.string as NSString
        let commentColor = highlighted.attributedString.attribute(
            .foregroundColor,
            at: nsString.range(of: "// Comment").location,
            effectiveRange: nil
        ) as? NSColor
        let keywordColor = highlighted.attributedString.attribute(
            .foregroundColor,
            at: nsString.range(of: "struct").location,
            effectiveRange: nil
        ) as? NSColor
        let typeColor = highlighted.attributedString.attribute(
            .foregroundColor,
            at: nsString.range(of: "String").location,
            effectiveRange: nil
        ) as? NSColor
        let stringColor = highlighted.attributedString.attribute(
            .foregroundColor,
            at: nsString.range(of: "\"Preview Plus\"").location,
            effectiveRange: nil
        ) as? NSColor

        #expect(commentColor != nil)
        #expect(keywordColor != nil)
        #expect(typeColor != nil)
        #expect(stringColor != nil)
        #expect(keywordColor != palette.text)
        #expect(typeColor != keywordColor)
        #expect(stringColor != commentColor)
    }

    @Test("Preserves YAML hex strings containing # and Rust lifetimes")
    func yamlHexStringsAndRustLifetimes() {
        let palette = ThemeColorsSetting().resolvedPalette(for: .light)

        let yamlSource = "color: \"#ff0000\" # comment\n"
        let yamlResult = CodeSyntaxHighlighter.highlight(
            source: yamlSource,
            descriptor: CodeLanguageCatalog.descriptor(forLanguageID: "yaml"),
            palette: palette,
            fontSize: 13,
            tabWidth: 4
        )
        let yamlNS = yamlResult.attributedString.string as NSString
        let hexColor = yamlResult.attributedString.attribute(
            .foregroundColor,
            at: yamlNS.range(of: "#ff0000").location,
            effectiveRange: nil
        ) as? NSColor
        let commentColor = yamlResult.attributedString.attribute(
            .foregroundColor,
            at: yamlNS.range(of: "# comment").location,
            effectiveRange: nil
        ) as? NSColor
        #expect(hexColor != nil)
        #expect(commentColor != nil)
        #expect(hexColor != commentColor)

        let rustSource = "fn longest<'a>(x: &'a str) -> usize { 42 }\n"
        let rustResult = CodeSyntaxHighlighter.highlight(
            source: rustSource,
            descriptor: CodeLanguageCatalog.descriptor(forLanguageID: "rust"),
            palette: palette,
            fontSize: 13,
            tabWidth: 4
        )
        let rustNS = rustResult.attributedString.string as NSString
        let strKeywordColor = rustResult.attributedString.attribute(
            .foregroundColor,
            at: rustNS.range(of: "usize").location,
            effectiveRange: nil
        ) as? NSColor
        let numberColor = rustResult.attributedString.attribute(
            .foregroundColor,
            at: rustNS.range(of: "42").location,
            effectiveRange: nil
        ) as? NSColor
        #expect(strKeywordColor != palette.text)
        #expect(numberColor != palette.text)
        #expect(strKeywordColor != numberColor)
    }
}
