//
//  CodeSyntaxHighlighter.swift
//  CodeQuickLook
//

import AppKit
import PreviewCore

struct CodeHighlightResult: @unchecked Sendable {
    let attributedString: NSAttributedString
    let lineCount: Int
}

enum CodeSyntaxHighlighter {
    private struct TokenColors {
        let base: NSColor
        let keyword: NSColor
        let type: NSColor
        let string: NSColor
        let number: NSColor
        let comment: NSColor
        let property: NSColor
        let directive: NSColor
        let diffAdded: NSColor
        let diffAddedBg: NSColor
        let diffRemoved: NSColor
        let diffRemovedBg: NSColor
        let diffHunk: NSColor
        let logError: NSColor
        let logWarning: NSColor
        let logInfo: NSColor

        init(palette: ResolvedThemePalette) {
            base = palette.text
            let isDark = palette.colorScheme == .dark
            if isDark {
                keyword = NSColor(srgbRed: 0.99, green: 0.42, blue: 0.65, alpha: 1)
                type = NSColor(srgbRed: 0.52, green: 0.84, blue: 0.98, alpha: 1)
                string = NSColor(srgbRed: 0.99, green: 0.56, blue: 0.44, alpha: 1)
                number = NSColor(srgbRed: 0.82, green: 0.74, blue: 0.98, alpha: 1)
                comment = NSColor(srgbRed: 0.50, green: 0.56, blue: 0.62, alpha: 1)
                property = palette.link
                directive = NSColor(srgbRed: 0.98, green: 0.68, blue: 0.34, alpha: 1)
                diffAdded = NSColor(srgbRed: 0.53, green: 0.91, blue: 0.56, alpha: 1)
                diffAddedBg = NSColor(srgbRed: 0.14, green: 0.32, blue: 0.18, alpha: 0.45)
                diffRemoved = NSColor(srgbRed: 0.99, green: 0.54, blue: 0.53, alpha: 1)
                diffRemovedBg = NSColor(srgbRed: 0.38, green: 0.15, blue: 0.16, alpha: 0.45)
                diffHunk = palette.link
                logError = NSColor(srgbRed: 0.99, green: 0.45, blue: 0.45, alpha: 1)
                logWarning = NSColor(srgbRed: 0.99, green: 0.76, blue: 0.34, alpha: 1)
                logInfo = palette.link
            } else {
                keyword = NSColor(srgbRed: 0.68, green: 0.11, blue: 0.49, alpha: 1)
                type = NSColor(srgbRed: 0.11, green: 0.39, blue: 0.58, alpha: 1)
                string = NSColor(srgbRed: 0.77, green: 0.10, blue: 0.09, alpha: 1)
                number = NSColor(srgbRed: 0.11, green: 0.00, blue: 0.81, alpha: 1)
                comment = NSColor(srgbRed: 0.36, green: 0.42, blue: 0.47, alpha: 1)
                property = palette.link
                directive = NSColor(srgbRed: 0.52, green: 0.25, blue: 0.04, alpha: 1)
                diffAdded = NSColor(srgbRed: 0.09, green: 0.48, blue: 0.17, alpha: 1)
                diffAddedBg = NSColor(srgbRed: 0.85, green: 0.96, blue: 0.87, alpha: 1)
                diffRemoved = NSColor(srgbRed: 0.75, green: 0.12, blue: 0.14, alpha: 1)
                diffRemovedBg = NSColor(srgbRed: 0.99, green: 0.89, blue: 0.89, alpha: 1)
                diffHunk = palette.link
                logError = NSColor(srgbRed: 0.78, green: 0.12, blue: 0.14, alpha: 1)
                logWarning = NSColor(srgbRed: 0.68, green: 0.40, blue: 0.02, alpha: 1)
                logInfo = palette.link
            }
        }
    }

    static func highlight(
        source: String,
        descriptor: CodeLanguageDescriptor,
        palette: ResolvedThemePalette,
        fontSize: CGFloat,
        tabWidth: Int
    ) -> CodeHighlightResult {
        let font = NSFont.monospacedSystemFont(ofSize: fontSize, weight: .regular)
        let boldFont = NSFont.monospacedSystemFont(ofSize: fontSize, weight: .semibold)
        let colors = TokenColors(palette: palette)

        let paragraph = NSMutableParagraphStyle()
        let spaceWidth = (" " as NSString).size(withAttributes: [.font: font]).width
        let tabInterval = max(spaceWidth * CGFloat(tabWidth), 16)
        paragraph.defaultTabInterval = tabInterval
        paragraph.tabStops = []
        paragraph.lineHeightMultiple = 1.25

        let output = NSMutableAttributedString(
            string: source,
            attributes: [
                .font: font,
                .foregroundColor: colors.base,
                .paragraphStyle: paragraph,
            ]
        )

        let lineCount: Int
        if source.isEmpty {
            lineCount = 1
        } else {
            let body = source.hasSuffix("\n") ? source.dropLast() : source[...]
            lineCount = max(1, body.reduce(into: 1) { count, ch in
                if ch == "\n" { count += 1 }
            })
        }

        guard !source.isEmpty else {
            return CodeHighlightResult(attributedString: output, lineCount: lineCount)
        }

        switch descriptor.family {
        case .plain:
            break
        case .diff:
            highlightDiff(source: source, output: output, colors: colors, boldFont: boldFont)
        case .log:
            highlightLog(source: source, output: output, colors: colors, boldFont: boldFont)
        case .keyValue:
            highlightKeyValue(source: source, output: output, descriptor: descriptor, colors: colors, boldFont: boldFont)
        case .markup:
            highlightMarkup(source: source, output: output, colors: colors)
        case .cLike, .scriptHash, .sql:
            highlightCode(
                source: source,
                output: output,
                descriptor: descriptor,
                colors: colors,
                boldFont: boldFont
            )
        }

        return CodeHighlightResult(attributedString: output, lineCount: lineCount)
    }

    // MARK: - Code Scanner (C-like, Hash-script, SQL)

    private static func highlightCode(
        source: String,
        output: NSMutableAttributedString,
        descriptor: CodeLanguageDescriptor,
        colors: TokenColors,
        boldFont: NSFont
    ) {
        let utf16 = Array(source.utf16)
        let count = utf16.count
        var i = 0

        let supportsSlashSlash = descriptor.family == .cLike
        let supportsBlockComment = descriptor.family == .cLike || descriptor.family == .sql
        let supportsHashComment = descriptor.family == .scriptHash || descriptor.id == "hcl"
        let supportsDashDash = descriptor.family == .sql
        let supportsBacktickString = descriptor.id == "javascript" || descriptor.id == "typescript" || descriptor.id == "go" || descriptor.id == "bash"

        while i < count {
            let c = utf16[i]

            // Line comments
            if (supportsSlashSlash && c == 0x2F && i + 1 < count && utf16[i + 1] == 0x2F)
                || (supportsDashDash && c == 0x2D && i + 1 < count && utf16[i + 1] == 0x2D)
                || (supportsHashComment && c == 0x23) {
                let start = i
                while i < count && utf16[i] != 0x0A { i += 1 }
                output.addAttribute(.foregroundColor, value: colors.comment, range: NSRange(location: start, length: i - start))
                continue
            }

            // Block comments /* ... */
            if supportsBlockComment && c == 0x2F && i + 1 < count && utf16[i + 1] == 0x2A {
                let start = i
                i += 2
                while i + 1 < count && !(utf16[i] == 0x2A && utf16[i + 1] == 0x2F) {
                    i += 1
                }
                i = min(count, i + 2)
                output.addAttribute(.foregroundColor, value: colors.comment, range: NSRange(location: start, length: i - start))
                continue
            }

            // Strings ("...", '...', `...`)
            if c == 0x22 || c == 0x27 || (supportsBacktickString && c == 0x60) {
                let quote = c
                let start = i
                i += 1
                while i < count {
                    let cur = utf16[i]
                    if cur == 0x5C { // backslash
                        i += (i + 1 < count) ? 2 : 1
                        continue
                    }
                    if cur == quote {
                        i += 1
                        break
                    }
                    if cur == 0x0A && quote != 0x60 {
                        break
                    }
                    i += 1
                }
                output.addAttribute(.foregroundColor, value: colors.string, range: NSRange(location: start, length: i - start))
                continue
            }

            // Preprocessor / @attributes
            if c == 0x23 || c == 0x40 {
                let start = i
                i += 1
                while i < count && isIdentifierPart(utf16[i]) { i += 1 }
                if i > start + 1 {
                    let token = String(utf16CodeUnits: Array(utf16[start..<i]), count: i - start)
                    let range = NSRange(location: start, length: i - start)
                    if descriptor.keywords.contains(token) {
                        output.addAttributes([.foregroundColor: colors.keyword, .font: boldFont], range: range)
                    } else {
                        output.addAttribute(.foregroundColor, value: colors.directive, range: range)
                    }
                    continue
                }
            }

            // Numbers
            if isDigit(c) && (i == 0 || !isIdentifierPart(utf16[i - 1])) {
                let start = i
                i += 1
                while i < count && (isIdentifierPart(utf16[i]) || utf16[i] == 0x2E) {
                    i += 1
                }
                output.addAttribute(.foregroundColor, value: colors.number, range: NSRange(location: start, length: i - start))
                continue
            }

            // Identifiers & keywords
            if isIdentifierStart(c) {
                let start = i
                i += 1
                while i < count && isIdentifierPart(utf16[i]) {
                    i += 1
                }
                let token = String(utf16CodeUnits: Array(utf16[start..<i]), count: i - start)
                let range = NSRange(location: start, length: i - start)
                if descriptor.keywords.contains(token) {
                    output.addAttributes([.foregroundColor: colors.keyword, .font: boldFont], range: range)
                } else if descriptor.typeKeywords.contains(token) {
                    output.addAttribute(.foregroundColor, value: colors.type, range: range)
                }
                continue
            }

            i += 1
        }
    }

    // MARK: - Markup (HTML / XML)

    private static func highlightMarkup(
        source: String,
        output: NSMutableAttributedString,
        colors: TokenColors
    ) {
        let ns = source as NSString
        let fullRange = NSRange(location: 0, length: ns.length)

        let patterns: [(String, NSColor)] = [
            (#"</?[A-Za-z_][A-Za-z0-9_:-]*"#, colors.keyword),
            (#"/?>"#, colors.keyword),
            (#"\s([A-Za-z_:][A-Za-z0-9_.:-]*)(?=\s*=)"#, colors.property),
            (#""[^"\n]*"|'[^'\n]*'"#, colors.string),
            (#"<!--[\s\S]*?-->"#, colors.comment),
        ]
        for (pattern, color) in patterns {
            guard let regex = try? NSRegularExpression(pattern: pattern) else { continue }
            for match in regex.matches(in: source, range: fullRange) {
                let targetRange = match.numberOfRanges > 1 ? match.range(at: 1) : match.range
                output.addAttribute(.foregroundColor, value: color, range: targetRange)
            }
        }
    }

    // MARK: - Key-Value (YAML / TOML / INI / .env)

    private static func highlightKeyValue(
        source: String,
        output: NSMutableAttributedString,
        descriptor: CodeLanguageDescriptor,
        colors: TokenColors,
        boldFont: NSFont
    ) {
        let ns = source as NSString
        let fullRange = NSRange(location: 0, length: ns.length)

        if let sectionRegex = try? NSRegularExpression(pattern: #"(?m)^\s*\[[^\]]+\]"#) {
            for match in sectionRegex.matches(in: source, range: fullRange) {
                output.addAttributes([.foregroundColor: colors.keyword, .font: boldFont], range: match.range)
            }
        }
        if let keyRegex = try? NSRegularExpression(pattern: #"(?m)^[ \t-]*([A-Za-z0-9_.-]+)[ \t]*[:=]"#) {
            for match in keyRegex.matches(in: source, range: fullRange) {
                output.addAttribute(.foregroundColor, value: colors.property, range: match.range(at: 1))
            }
        }
        if let stringRegex = try? NSRegularExpression(pattern: #""([^"\\\n]|\\.)*"|'[^'\n]*'"#) {
            for match in stringRegex.matches(in: source, range: fullRange) {
                output.addAttribute(.foregroundColor, value: colors.string, range: match.range)
            }
        }
        if let numRegex = try? NSRegularExpression(pattern: #"(?<=[:=\s])-?\b\d+(?:\.\d+)?\b"#) {
            for match in numRegex.matches(in: source, range: fullRange) {
                output.addAttribute(.foregroundColor, value: colors.number, range: match.range)
            }
        }
        let commentPattern = descriptor.id == "ini" ? #"(?m)[;#].*$"# : #"(?m)#.*$"#
        if let commentRegex = try? NSRegularExpression(pattern: commentPattern) {
            for match in commentRegex.matches(in: source, range: fullRange) {
                output.addAttribute(.foregroundColor, value: colors.comment, range: match.range)
            }
        }
    }

    // MARK: - Diff & Log

    private static func highlightDiff(
        source: String,
        output: NSMutableAttributedString,
        colors: TokenColors,
        boldFont: NSFont
    ) {
        let ns = source as NSString
        ns.enumerateSubstrings(in: NSRange(location: 0, length: ns.length), options: [.byLines, .substringNotRequired]) { _, lineRange, _, _ in
            let line = ns.substring(with: lineRange)
            if line.hasPrefix("@@") {
                output.addAttributes([.foregroundColor: colors.diffHunk, .font: boldFont], range: lineRange)
            } else if line.hasPrefix("+++") || line.hasPrefix("---") || line.hasPrefix("diff ") || line.hasPrefix("index ") {
                output.addAttributes([.foregroundColor: colors.comment, .font: boldFont], range: lineRange)
            } else if line.hasPrefix("+") {
                output.addAttributes([.foregroundColor: colors.diffAdded, .backgroundColor: colors.diffAddedBg], range: lineRange)
            } else if line.hasPrefix("-") {
                output.addAttributes([.foregroundColor: colors.diffRemoved, .backgroundColor: colors.diffRemovedBg], range: lineRange)
            }
        }
    }

    private static func highlightLog(
        source: String,
        output: NSMutableAttributedString,
        colors: TokenColors,
        boldFont: NSFont
    ) {
        let ns = source as NSString
        let fullRange = NSRange(location: 0, length: ns.length)

        let rules: [(String, [NSAttributedString.Key: Any])] = [
            (#"\b\d{4}-\d{2}-\d{2}[T ]\d{2}:\d{2}:\d{2}(?:\.\d+)?(?:Z|[+-]\d{2}:?\d{2})?\b"#, [.foregroundColor: colors.comment]),
            (#"\b(?:ERROR|FATAL|CRITICAL|PANIC|FAIL|FAILED)\b"#, [.foregroundColor: colors.logError, .font: boldFont]),
            (#"\b(?:WARN|WARNING)\b"#, [.foregroundColor: colors.logWarning, .font: boldFont]),
            (#"\b(?:INFO|DEBUG|TRACE|NOTICE)\b"#, [.foregroundColor: colors.logInfo, .font: boldFont]),
        ]
        for (pattern, attrs) in rules {
            guard let regex = try? NSRegularExpression(pattern: pattern) else { continue }
            for match in regex.matches(in: source, range: fullRange) {
                output.addAttributes(attrs, range: match.range)
            }
        }
    }

    private static func isDigit(_ unit: unichar) -> Bool {
        unit >= 0x30 && unit <= 0x39
    }

    private static func isIdentifierStart(_ unit: unichar) -> Bool {
        (unit >= 0x41 && unit <= 0x5A)
            || (unit >= 0x61 && unit <= 0x7A)
            || unit == 0x5F
    }

    private static func isIdentifierPart(_ unit: unichar) -> Bool {
        isIdentifierStart(unit) || isDigit(unit)
    }
}
