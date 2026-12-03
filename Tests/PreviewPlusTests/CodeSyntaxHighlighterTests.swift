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
        #expect(CodeLanguageCatalog.descriptor(for: URL(fileURLWithPath: "/tmp/init.lua")).id == "lua")
        #expect(CodeLanguageCatalog.descriptor(for: URL(fileURLWithPath: "/tmp/build.zig")).badge == "ZIG")
        #expect(CodeLanguageCatalog.descriptor(for: URL(fileURLWithPath: "/tmp/App.vue")).family == .markup)
        #expect(CodeLanguageCatalog.descriptor(for: URL(fileURLWithPath: "/tmp/schema.prisma")).id == "prisma")
        #expect(CodeLanguageCatalog.descriptor(for: URL(fileURLWithPath: "/tmp/subtitles.srt")).family == .subtitle)
        #expect(CodeLanguageCatalog.descriptor(for: URL(fileURLWithPath: "/tmp/api.http")).family == .http)
        #expect(CodeLanguageCatalog.descriptor(for: URL(fileURLWithPath: "/tmp/paper.tex")).family == .latex)
    }

    @Test("Highlights Swift, YAML, Diff, and Log sources into attributed strings")
    func highlightsMultipleLanguages() {
        let colorScheme: PreviewColorScheme = .light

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
            colorScheme: colorScheme,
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
            colorScheme: colorScheme,
            fontSize: 13,
            tabWidth: 4
        )
        #expect(diffResult.lineCount == 3)

        let logSource = "2026-11-30T10:00:00Z ERROR Disk full\n2026-11-30T10:00:01Z INFO Recovered"
        let logResult = CodeSyntaxHighlighter.highlight(
            source: logSource,
            descriptor: CodeLanguageCatalog.descriptor(forLanguageID: "log"),
            colorScheme: colorScheme,
            fontSize: 13,
            tabWidth: 4
        )
        #expect(logResult.lineCount == 2)
    }

    @Test("Handles trailing newlines, CRLF, and highlights Swift tokens")
    func trailingNewlineLineCountAndSwiftTokens() {
        let colorScheme: PreviewColorScheme = .light
        let swift = CodeLanguageCatalog.descriptor(forLanguageID: "swift")

        let trailingNewline = CodeSyntaxHighlighter.highlight(
            source: "let x = 1\nprint(x)\n",
            descriptor: swift,
            colorScheme: colorScheme,
            fontSize: 13,
            tabWidth: 4
        )
        #expect(trailingNewline.lineCount == 2)

        let crlfTrailing = CodeSyntaxHighlighter.highlight(
            source: "let x = 1\r\nprint(x)\r\n",
            descriptor: swift,
            colorScheme: colorScheme,
            fontSize: 13,
            tabWidth: 4
        )
        #expect(crlfTrailing.lineCount == 2)

        let crlfSingle = CodeSyntaxHighlighter.highlight(
            source: "\r\n",
            descriptor: swift,
            colorScheme: colorScheme,
            fontSize: 13,
            tabWidth: 4
        )
        #expect(crlfSingle.lineCount == 1)

        let singleNewline = CodeSyntaxHighlighter.highlight(
            source: "\n",
            descriptor: swift,
            colorScheme: colorScheme,
            fontSize: 13,
            tabWidth: 4
        )
        #expect(singleNewline.lineCount == 1)

        let empty = CodeSyntaxHighlighter.highlight(
            source: "",
            descriptor: swift,
            colorScheme: colorScheme,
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
            colorScheme: colorScheme,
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
        #expect(typeColor != keywordColor)
        #expect(stringColor != commentColor)
    }

    @Test("Preserves YAML hex strings containing # and Rust lifetimes")
    func yamlHexStringsAndRustLifetimes() {
        let colorScheme: PreviewColorScheme = .light

        let yamlSource = "color: \"#ff0000\" # comment\n"
        let yamlResult = CodeSyntaxHighlighter.highlight(
            source: yamlSource,
            descriptor: CodeLanguageCatalog.descriptor(forLanguageID: "yaml"),
            colorScheme: colorScheme,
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
            colorScheme: colorScheme,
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
        #expect(strKeywordColor != numberColor)
    }

    @Test("Highlights subtitles, HTTP, LaTeX, Lua, Batch, and handles @/# tokens & ReDoS safely")
    func highlightsNewFamiliesCommentsAndRegressions() {
        let colorScheme: PreviewColorScheme = .light

        let srt = """
        1
        00:00:01,000 --> 00:00:03,500
        <i>Hello</i> world
        """
        let srtResult = CodeSyntaxHighlighter.highlight(
            source: srt,
            descriptor: CodeLanguageCatalog.descriptor(forLanguageID: "srt"),
            colorScheme: colorScheme,
            fontSize: 13,
            tabWidth: 4
        )
        let srtNS = srtResult.attributedString.string as NSString
        let cueColor = srtResult.attributedString.attribute(
            .foregroundColor,
            at: srtNS.range(of: "00:00:01,000 --> 00:00:03,500").location,
            effectiveRange: nil
        ) as? NSColor
        #expect(cueColor != nil)

        let http = """
        ### List items
        GET https://api.example.com/{{version}}/items
        Authorization: Bearer token
        """
        let httpResult = CodeSyntaxHighlighter.highlight(
            source: http,
            descriptor: CodeLanguageCatalog.descriptor(forLanguageID: "http"),
            colorScheme: colorScheme,
            fontSize: 13,
            tabWidth: 4
        )
        let httpNS = httpResult.attributedString.string as NSString
        let methodColor = httpResult.attributedString.attribute(
            .foregroundColor,
            at: httpNS.range(of: "GET").location,
            effectiveRange: nil
        ) as? NSColor
        #expect(methodColor != nil)

        // Verify `#` followed by `"` in Python and `@` followed by comment/keyword in Swift
        let swiftAt = "@MainActor func run() {}\nlet d = [\"a\": 1]\n"
        let swiftAtResult = CodeSyntaxHighlighter.highlight(
            source: swiftAt,
            descriptor: CodeLanguageCatalog.descriptor(forLanguageID: "swift"),
            colorScheme: .dark,
            fontSize: 13,
            tabWidth: 4
        )
        let swiftAtNS = swiftAtResult.attributedString.string as NSString
        let funcColor = swiftAtResult.attributedString.attribute(
            .foregroundColor,
            at: swiftAtNS.range(of: "func").location,
            effectiveRange: nil
        ) as? NSColor
        let attrColor = swiftAtResult.attributedString.attribute(
            .foregroundColor,
            at: swiftAtNS.range(of: "@MainActor").location,
            effectiveRange: nil
        ) as? NSColor
        #expect(funcColor != attrColor)

        let bat = "REM hello\n:: comment\n@echo off\nset X=1\n"
        let batResult = CodeSyntaxHighlighter.highlight(
            source: bat,
            descriptor: CodeLanguageCatalog.descriptor(for: URL(fileURLWithPath: "/tmp/build.bat")),
            colorScheme: colorScheme,
            fontSize: 13,
            tabWidth: 4
        )
        let batNS = batResult.attributedString.string as NSString
        let remColor = batResult.attributedString.attribute(
            .foregroundColor,
            at: batNS.range(of: "REM hello").location,
            effectiveRange: nil
        ) as? NSColor
        let setColor = batResult.attributedString.attribute(
            .foregroundColor,
            at: batNS.range(of: "set").location,
            effectiveRange: nil
        ) as? NSColor
        #expect(remColor != setColor)

        let tex = "% comment \\$5\n\\section{Intro} $x^2$\n"
        let texResult = CodeSyntaxHighlighter.highlight(
            source: tex,
            descriptor: CodeLanguageCatalog.descriptor(forLanguageID: "latex"),
            colorScheme: colorScheme,
            fontSize: 13,
            tabWidth: 4
        )
        let texNS = texResult.attributedString.string as NSString
        let cmdColor = texResult.attributedString.attribute(
            .foregroundColor,
            at: texNS.range(of: "\\section").location,
            effectiveRange: nil
        ) as? NSColor
        let texCommentColor = texResult.attributedString.attribute(
            .foregroundColor,
            at: texNS.range(of: "% comment").location,
            effectiveRange: nil
        ) as? NSColor
        #expect(cmdColor != texCommentColor)

        let luaResult = CodeSyntaxHighlighter.highlight(
            source: "-- lua comment\nlocal x = 1\n",
            descriptor: CodeLanguageCatalog.descriptor(forLanguageID: "lua"),
            colorScheme: colorScheme,
            fontSize: 13,
            tabWidth: 4
        )
        let luaNS = luaResult.attributedString.string as NSString
        let luaCommentColor = luaResult.attributedString.attribute(
            .foregroundColor,
            at: luaNS.range(of: "-- lua comment").location,
            effectiveRange: nil
        ) as? NSColor
        #expect(luaCommentColor != nil)

        // Pathological unclosed markup comment / string should finish quickly (no ReDoS)
        let pathologicalXML = "<!--" + String(repeating: "-", count: 10_000) + "unclosed"
        let start = CFAbsoluteTimeGetCurrent()
        _ = CodeSyntaxHighlighter.highlight(
            source: pathologicalXML,
            descriptor: CodeLanguageCatalog.descriptor(forLanguageID: "xml"),
            colorScheme: colorScheme,
            fontSize: 13,
            tabWidth: 4
        )
        #expect(CFAbsoluteTimeGetCurrent() - start < 1.0)

        // Pathological key-value dash lines must not trigger quadratic kvKeyRegex backtracking
        let dashRun = String(repeating: "-", count: 50_000)
        let spacedDashes = String(repeating: "- ", count: 25_000)
        let kvStart = CFAbsoluteTimeGetCurrent()
        _ = CodeSyntaxHighlighter.highlight(
            source: dashRun + "\n" + spacedDashes,
            descriptor: CodeLanguageCatalog.descriptor(forLanguageID: "yaml"),
            colorScheme: colorScheme,
            fontSize: 13,
            tabWidth: 4
        )
        _ = CodeSyntaxHighlighter.highlight(
            source: dashRun + "\n" + spacedDashes,
            descriptor: CodeLanguageCatalog.descriptor(forLanguageID: "ini"),
            colorScheme: colorScheme,
            fontSize: 13,
            tabWidth: 4
        )
        #expect(CFAbsoluteTimeGetCurrent() - kvStart < 0.5)

        let yamlListItem = "- host: localhost\n"
        let yamlListResult = CodeSyntaxHighlighter.highlight(
            source: yamlListItem,
            descriptor: CodeLanguageCatalog.descriptor(forLanguageID: "yaml"),
            colorScheme: colorScheme,
            fontSize: 13,
            tabWidth: 4
        )
        let yamlListNS = yamlListResult.attributedString.string as NSString
        let dashColor = yamlListResult.attributedString.attribute(.foregroundColor, at: 0, effectiveRange: nil) as? NSColor
        let hostKeyColor = yamlListResult.attributedString.attribute(
            .foregroundColor,
            at: yamlListNS.range(of: "host").location,
            effectiveRange: nil
        ) as? NSColor
        #expect(hostKeyColor != nil)
        #expect(dashColor != hostKeyColor)
    }
}
