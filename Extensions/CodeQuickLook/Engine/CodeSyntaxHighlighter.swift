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

        output.beginEditing()
        defer { output.endEditing() }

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
        let isRust = descriptor.id == "rust"

        utf16.withUnsafeBufferPointer { buffer in
            while i < count {
                let c = buffer[i]

                // Line comments
                if (supportsSlashSlash && c == 0x2F && i + 1 < count && buffer[i + 1] == 0x2F)
                    || (supportsDashDash && c == 0x2D && i + 1 < count && buffer[i + 1] == 0x2D)
                    || (supportsHashComment && c == 0x23) {
                    let start = i
                    while i < count && buffer[i] != 0x0A { i += 1 }
                    output.addAttribute(.foregroundColor, value: colors.comment, range: NSRange(location: start, length: i - start))
                    continue
                }

                // Block comments /* ... */
                if supportsBlockComment && c == 0x2F && i + 1 < count && buffer[i + 1] == 0x2A {
                    let start = i
                    i += 2
                    while i + 1 < count && !(buffer[i] == 0x2A && buffer[i + 1] == 0x2F) {
                        i += 1
                    }
                    i = min(count, i + 2)
                    output.addAttribute(.foregroundColor, value: colors.comment, range: NSRange(location: start, length: i - start))
                    continue
                }

                // Rust lifetimes ('a, 'static, '_) vs char literals ('x', '\n', '\u{...}')
                if isRust && c == 0x27 {
                    if let charEnd = rustCharLiteralEnd(in: buffer, from: i, count: count) {
                        output.addAttribute(.foregroundColor, value: colors.string, range: NSRange(location: i, length: charEnd - i))
                        i = charEnd
                    } else {
                        i += 1
                        while i < count && isIdentifierPart(buffer[i]) { i += 1 }
                    }
                    continue
                }

                // Strings ("...", '...', `...`)
                if c == 0x22 || c == 0x27 || (supportsBacktickString && c == 0x60) {
                    let quote = c
                    let start = i
                    i += 1
                    while i < count {
                        let cur = buffer[i]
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
                    while i < count && isIdentifierPart(buffer[i]) { i += 1 }
                    if i > start + 1, let base = buffer.baseAddress {
                        let token = String(utf16CodeUnits: base + start, count: i - start)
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
                if isDigit(c) && (i == 0 || !isIdentifierPart(buffer[i - 1])) {
                    let start = i
                    i += 1
                    while i < count && (isIdentifierPart(buffer[i]) || buffer[i] == 0x2E) {
                        i += 1
                    }
                    output.addAttribute(.foregroundColor, value: colors.number, range: NSRange(location: start, length: i - start))
                    continue
                }

                // Identifiers & keywords
                if isIdentifierStart(c) {
                    let start = i
                    i += 1
                    while i < count && isIdentifierPart(buffer[i]) {
                        i += 1
                    }
                    if let base = buffer.baseAddress {
                        let token = String(utf16CodeUnits: base + start, count: i - start)
                        let range = NSRange(location: start, length: i - start)
                        if descriptor.keywords.contains(token) {
                            output.addAttributes([.foregroundColor: colors.keyword, .font: boldFont], range: range)
                        } else if descriptor.typeKeywords.contains(token) {
                            output.addAttribute(.foregroundColor, value: colors.type, range: range)
                        }
                    }
                    continue
                }

                i += 1
            }
        }
    }

    private static func rustCharLiteralEnd(
        in buffer: UnsafeBufferPointer<UInt16>,
        from start: Int,
        count: Int
    ) -> Int? {
        let next = start + 1
        guard next < count else { return nil }
        let first = buffer[next]
        if first == 0x0A || first == 0x27 { return nil }
        if first == 0x5C { // backslash escape
            var j = next + 1
            if j < count { j += 1 }
            let limit = min(count, start + 14)
            while j < limit {
                let u = buffer[j]
                if u == 0x27 { return j + 1 }
                if u == 0x0A { return nil }
                j += 1
            }
            return nil
        }
        // Single BMP char or surrogate pair followed immediately by '
        if next + 1 < count, buffer[next + 1] == 0x27 {
            return next + 2
        }
        if (0xD800...0xDBFF).contains(first), next + 2 < count, buffer[next + 2] == 0x27 {
            return next + 3
        }
        return nil
    }

    // MARK: - Markup (HTML / XML)

    private static let markupTagRegex = try! NSRegularExpression(pattern: #"</?[A-Za-z_][A-Za-z0-9_:-]*"#)
    private static let markupCloseRegex = try! NSRegularExpression(pattern: #"/?>"#)
    private static let markupAttrRegex = try! NSRegularExpression(pattern: #"\s([A-Za-z_:][A-Za-z0-9_.:-]*)(?=\s*=)"#)
    private static let markupStringRegex = try! NSRegularExpression(pattern: #""[^"\n]*"|'[^'\n]*'"#)
    private static let markupCommentRegex = try! NSRegularExpression(pattern: #"<!--[\s\S]*?-->"#)

    private static func highlightMarkup(
        source: String,
        output: NSMutableAttributedString,
        colors: TokenColors
    ) {
        let ns = source as NSString
        let fullRange = NSRange(location: 0, length: ns.length)

        let rules: [(NSRegularExpression, NSColor)] = [
            (markupTagRegex, colors.keyword),
            (markupCloseRegex, colors.keyword),
            (markupAttrRegex, colors.property),
            (markupStringRegex, colors.string),
            (markupCommentRegex, colors.comment),
        ]
        for (regex, color) in rules {
            for match in regex.matches(in: source, range: fullRange) {
                let targetRange = match.numberOfRanges > 1 ? match.range(at: 1) : match.range
                output.addAttribute(.foregroundColor, value: color, range: targetRange)
            }
        }
    }

    // MARK: - Key-Value (YAML / TOML / INI / .env)

    private static let kvSectionRegex = try! NSRegularExpression(pattern: #"(?m)^\s*\[[^\]]+\]"#)
    private static let kvKeyRegex = try! NSRegularExpression(pattern: #"(?m)^[ \t-]*([A-Za-z0-9_.-]+)[ \t]*[:=]"#)
    private static let kvStringRegex = try! NSRegularExpression(pattern: #""(?:[^"\\\n]|\\.)*"|'[^'\n]*'"#)
    private static let kvNumberRegex = try! NSRegularExpression(pattern: #"(?<=[:=\s])-?\b\d+(?:\.\d+)?\b"#)
    private static let kvIniCommentRegex = try! NSRegularExpression(pattern: #"(?m)[;#].*$"#)
    private static let kvHashCommentRegex = try! NSRegularExpression(pattern: #"(?m)#.*$"#)

    private static func highlightKeyValue(
        source: String,
        output: NSMutableAttributedString,
        descriptor: CodeLanguageDescriptor,
        colors: TokenColors,
        boldFont: NSFont
    ) {
        let ns = source as NSString
        let fullRange = NSRange(location: 0, length: ns.length)

        for match in kvSectionRegex.matches(in: source, range: fullRange) {
            output.addAttributes([.foregroundColor: colors.keyword, .font: boldFont], range: match.range)
        }
        for match in kvKeyRegex.matches(in: source, range: fullRange) {
            output.addAttribute(.foregroundColor, value: colors.property, range: match.range(at: 1))
        }
        for match in kvNumberRegex.matches(in: source, range: fullRange) {
            output.addAttribute(.foregroundColor, value: colors.number, range: match.range)
        }
        let commentRegex = descriptor.id == "ini" ? kvIniCommentRegex : kvHashCommentRegex
        for match in commentRegex.matches(in: source, range: fullRange) {
            output.addAttribute(.foregroundColor, value: colors.comment, range: match.range)
        }
        // Highlight strings after comments so `#` inside quoted values (e.g. "#ff0000") keeps string color.
        for match in kvStringRegex.matches(in: source, range: fullRange) {
            output.addAttribute(.foregroundColor, value: colors.string, range: match.range)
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

    private static let logTimestampRegex = try! NSRegularExpression(pattern: #"\b\d{4}-\d{2}-\d{2}[T ]\d{2}:\d{2}:\d{2}(?:\.\d+)?(?:Z|[+-]\d{2}:?\d{2})?\b"#)
    private static let logErrorRegex = try! NSRegularExpression(pattern: #"\b(?:ERROR|FATAL|CRITICAL|PANIC|FAIL|FAILED)\b"#)
    private static let logWarnRegex = try! NSRegularExpression(pattern: #"\b(?:WARN|WARNING)\b"#)
    private static let logInfoRegex = try! NSRegularExpression(pattern: #"\b(?:INFO|DEBUG|TRACE|NOTICE)\b"#)

    private static func highlightLog(
        source: String,
        output: NSMutableAttributedString,
        colors: TokenColors,
        boldFont: NSFont
    ) {
        let ns = source as NSString
        let fullRange = NSRange(location: 0, length: ns.length)

        let rules: [(NSRegularExpression, [NSAttributedString.Key: Any])] = [
            (logTimestampRegex, [.foregroundColor: colors.comment]),
            (logErrorRegex, [.foregroundColor: colors.logError, .font: boldFont]),
            (logWarnRegex, [.foregroundColor: colors.logWarning, .font: boldFont]),
            (logInfoRegex, [.foregroundColor: colors.logInfo, .font: boldFont]),
        ]
        for (regex, attrs) in rules {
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
