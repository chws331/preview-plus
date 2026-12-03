//
//  CodeSyntaxHighlighter.swift
//  CodeQuickLook
//
//  Lightweight native syntax highlighter producing NSAttributedString.
//

import AppKit
import PreviewCore

struct CodeHighlightResult: @unchecked Sendable {
    let attributedString: NSAttributedString
    let lineCount: Int
}

struct CodeSyntaxTypography: @unchecked Sendable {
    let font: NSFont
    let boldFont: NSFont
    let tabInterval: CGFloat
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

        init(colorScheme: PreviewColorScheme) {
            base = .labelColor
            if colorScheme == .dark {
                keyword = NSColor(srgbRed: 0.99, green: 0.42, blue: 0.65, alpha: 1)
                type = NSColor(srgbRed: 0.52, green: 0.84, blue: 0.98, alpha: 1)
                string = NSColor(srgbRed: 0.99, green: 0.56, blue: 0.44, alpha: 1)
                number = NSColor(srgbRed: 0.82, green: 0.74, blue: 0.98, alpha: 1)
                comment = NSColor(srgbRed: 0.50, green: 0.56, blue: 0.62, alpha: 1)
                property = NSColor(srgbRed: 0.25, green: 0.68, blue: 1.00, alpha: 1)
                directive = NSColor(srgbRed: 0.98, green: 0.68, blue: 0.34, alpha: 1)
                diffAdded = NSColor(srgbRed: 0.53, green: 0.91, blue: 0.56, alpha: 1)
                diffAddedBg = NSColor(srgbRed: 0.14, green: 0.32, blue: 0.18, alpha: 0.45)
                diffRemoved = NSColor(srgbRed: 0.99, green: 0.54, blue: 0.53, alpha: 1)
                diffRemovedBg = NSColor(srgbRed: 0.38, green: 0.15, blue: 0.16, alpha: 0.45)
                diffHunk = property
                logError = NSColor(srgbRed: 0.99, green: 0.45, blue: 0.45, alpha: 1)
                logWarning = NSColor(srgbRed: 0.99, green: 0.76, blue: 0.34, alpha: 1)
                logInfo = property
            } else {
                keyword = NSColor(srgbRed: 0.68, green: 0.11, blue: 0.49, alpha: 1)
                type = NSColor(srgbRed: 0.11, green: 0.39, blue: 0.58, alpha: 1)
                string = NSColor(srgbRed: 0.77, green: 0.10, blue: 0.09, alpha: 1)
                number = NSColor(srgbRed: 0.11, green: 0.00, blue: 0.81, alpha: 1)
                comment = NSColor(srgbRed: 0.36, green: 0.42, blue: 0.47, alpha: 1)
                property = NSColor(srgbRed: 0.00, green: 0.40, blue: 0.80, alpha: 1)
                directive = NSColor(srgbRed: 0.52, green: 0.25, blue: 0.04, alpha: 1)
                diffAdded = NSColor(srgbRed: 0.09, green: 0.48, blue: 0.17, alpha: 1)
                diffAddedBg = NSColor(srgbRed: 0.85, green: 0.96, blue: 0.87, alpha: 1)
                diffRemoved = NSColor(srgbRed: 0.75, green: 0.12, blue: 0.14, alpha: 1)
                diffRemovedBg = NSColor(srgbRed: 0.99, green: 0.89, blue: 0.89, alpha: 1)
                diffHunk = property
                logError = NSColor(srgbRed: 0.78, green: 0.12, blue: 0.14, alpha: 1)
                logWarning = NSColor(srgbRed: 0.68, green: 0.40, blue: 0.02, alpha: 1)
                logInfo = property
            }
        }
    }

    @MainActor
    static func precomputeTypography(fontSize: CGFloat, tabWidth: Int) -> CodeSyntaxTypography {
        let font = NSFont.monospacedSystemFont(ofSize: fontSize, weight: .regular)
        let boldFont = NSFont.monospacedSystemFont(ofSize: fontSize, weight: .semibold)
        let spaceWidth = (" " as NSString).size(withAttributes: [.font: font]).width
        let tabInterval = max(spaceWidth * CGFloat(tabWidth), 4)
        return CodeSyntaxTypography(font: font, boldFont: boldFont, tabInterval: tabInterval)
    }

    static func highlight(
        source: String,
        descriptor: CodeLanguageDescriptor,
        colorScheme: PreviewColorScheme,
        fontSize: CGFloat,
        tabWidth: Int,
        precomputedFont: NSFont? = nil,
        precomputedBoldFont: NSFont? = nil,
        precomputedTabInterval: CGFloat? = nil
    ) -> CodeHighlightResult {
        let font = precomputedFont ?? NSFont.monospacedSystemFont(ofSize: fontSize, weight: .regular)
        let boldFont = precomputedBoldFont ?? NSFont.monospacedSystemFont(ofSize: fontSize, weight: .semibold)
        let colors = TokenColors(colorScheme: colorScheme)

        let paragraph = NSMutableParagraphStyle()
        let tabInterval: CGFloat
        if let precomputedTabInterval {
            tabInterval = precomputedTabInterval
        } else {
            let spaceWidth = (" " as NSString).size(withAttributes: [.font: font]).width
            tabInterval = max(spaceWidth * CGFloat(tabWidth), 4)
        }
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

        let lineCount = countLines(in: source)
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
        case .subtitle:
            highlightSubtitle(source: source, output: output, colors: colors, boldFont: boldFont)
        case .http:
            highlightHTTP(source: source, output: output, colors: colors, boldFont: boldFont)
        case .latex:
            highlightLaTeX(source: source, output: output, colors: colors, boldFont: boldFont)
        case .keyValue:
            highlightKeyValue(source: source, output: output, descriptor: descriptor, colors: colors, boldFont: boldFont)
        case .batch:
            highlightBatch(source: source, output: output, descriptor: descriptor, colors: colors, boldFont: boldFont)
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

    private static func countLines(in source: String) -> Int {
        let utf16 = Array(source.utf16)
        guard !utf16.isEmpty else { return 1 }

        var end = utf16.count
        if utf16[end - 1] == 0x0A {
            end -= 1
            if end > 0 && utf16[end - 1] == 0x0D {
                end -= 1
            }
        } else if utf16[end - 1] == 0x0D {
            end -= 1
        }

        var count = 1
        var i = 0
        while i < end {
            let unit = utf16[i]
            if unit == 0x0D {
                count += 1
                if i + 1 < end && utf16[i + 1] == 0x0A {
                    i += 2
                    continue
                }
            } else if unit == 0x0A {
                count += 1
            }
            i += 1
        }
        return count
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
            && !["css", "ocaml", "clojure", "haskell"].contains(descriptor.id)
        let supportsBlockComment = descriptor.family == .cLike || descriptor.family == .sql
        let supportsDoubleQuoteComment = descriptor.id == "vim"
        let supportsHashComment = (descriptor.family == .scriptHash && descriptor.id != "vim")
            || ["hcl", "php", "graphql", "nix"].contains(descriptor.id)
        let supportsDashDash = descriptor.family == .sql || descriptor.id == "lua" || descriptor.id == "haskell"
        let supportsPercentComment = descriptor.id == "erlang"
        let supportsSemicolonComment = descriptor.id == "clojure" || descriptor.id == "wat"
        let supportsSingleQuoteStrings = !["ocaml", "clojure", "haskell"].contains(descriptor.id)
        let supportsBacktickString = ["javascript", "typescript", "go", "bash", "dart", "groovy", "gradle", "nix"].contains(descriptor.id)
        let isRust = descriptor.id == "rust"

        utf16.withUnsafeBufferPointer { buffer in
            while i < count {
                let c = buffer[i]

                // Line comments
                if (supportsSlashSlash && c == 0x2F && i + 1 < count && buffer[i + 1] == 0x2F)
                    || (supportsDashDash && c == 0x2D && i + 1 < count && buffer[i + 1] == 0x2D)
                    || (supportsHashComment && c == 0x23)
                    || (supportsPercentComment && c == 0x25)
                    || (supportsSemicolonComment && c == 0x3B)
                    || (supportsDoubleQuoteComment && c == 0x22) {
                    let start = i
                    while i < count && buffer[i] != 0x0A && buffer[i] != 0x0D { i += 1 }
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
                if c == 0x22
                    || (supportsSingleQuoteStrings && c == 0x27)
                    || (supportsBacktickString && c == 0x60) {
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
                        if (cur == 0x0A || cur == 0x0D) && quote != 0x60 {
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
                    }
                    continue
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
        if first == 0x0A || first == 0x0D || first == 0x27 { return nil }
        if first == 0x5C { // backslash escape
            var j = next + 1
            if j < count { j += 1 }
            let limit = min(count, start + 14)
            while j < limit {
                let u = buffer[j]
                if u == 0x27 { return j + 1 }
                if u == 0x0A || u == 0x0D { return nil }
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

    // MARK: - Markup (XML / XSL)

    private static let markupTagRegex = try! NSRegularExpression(pattern: #"</?[A-Za-z_][A-Za-z0-9_:-]*"#)
    private static let markupCloseRegex = try! NSRegularExpression(pattern: #"/?>"#)
    private static let markupAttrRegex = try! NSRegularExpression(pattern: #"\s([A-Za-z_:][A-Za-z0-9_.:-]*)(?=\s*=)"#)
    private static let markupStringRegex = try! NSRegularExpression(pattern: #""[^"\r\n]*"|'[^'\r\n]*'"#)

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
        ]
        for (regex, color) in rules {
            for match in regex.matches(in: source, range: fullRange) {
                let targetRange = match.numberOfRanges > 1 ? match.range(at: 1) : match.range
                output.addAttribute(.foregroundColor, value: color, range: targetRange)
            }
        }

        // Linear O(N) scan for <!-- ... --> comments to avoid quadratic regex backtracking.
        var searchLocation = 0
        while searchLocation < ns.length {
            let openRange = ns.range(of: "<!--", range: NSRange(location: searchLocation, length: ns.length - searchLocation))
            guard openRange.location != NSNotFound else { break }
            let afterOpen = openRange.location + openRange.length
            let closeRange = ns.range(of: "-->", range: NSRange(location: afterOpen, length: ns.length - afterOpen))
            let endLocation = closeRange.location != NSNotFound
                ? (closeRange.location + closeRange.length)
                : ns.length
            output.addAttribute(
                .foregroundColor,
                value: colors.comment,
                range: NSRange(location: openRange.location, length: endLocation - openRange.location)
            )
            searchLocation = endLocation
        }
    }

    // MARK: - Key-Value (YAML / TOML / INI / .env)

    private static let kvSectionRegex = try! NSRegularExpression(pattern: #"^[ \t]*\[[^\]\r\n]+\][ \t]*$"#)
    private static let kvKeyRegex = try! NSRegularExpression(pattern: #"^[ \t]*(?:-[ \t]+)*([A-Za-z0-9_.-]+)[ \t]*[:=]"#)
    private static let kvNumberRegex = try! NSRegularExpression(pattern: #"(?<=[:=\s])-?\b\d+(?:\.\d+)?\b"#)

    private static func highlightKeyValue(
        source: String,
        output: NSMutableAttributedString,
        descriptor: CodeLanguageDescriptor,
        colors: TokenColors,
        boldFont: NSFont
    ) {
        let ns = source as NSString
        let allowsSemicolonComment = descriptor.id == "ini"

        ns.enumerateSubstrings(
            in: NSRange(location: 0, length: ns.length),
            options: [.byLines, .substringNotRequired]
        ) { _, lineRange, _, _ in
            guard lineRange.length > 0 else { return }

            let utf16 = (ns.substring(with: lineRange)).utf16
            var stringRanges: [NSRange] = []
            var commentStartOffset: Int?

            var index = utf16.startIndex
            var offset = 0
            while index < utf16.endIndex {
                let unit = utf16[index]
                if unit == 0x22 || unit == 0x27 { // " or '
                    let quote = unit
                    let strStart = offset
                    utf16.formIndex(after: &index)
                    offset += 1
                    while index < utf16.endIndex {
                        let cur = utf16[index]
                        if cur == 0x5C && quote == 0x22 {
                            utf16.formIndex(after: &index)
                            offset += 1
                            if index < utf16.endIndex {
                                utf16.formIndex(after: &index)
                                offset += 1
                            }
                            continue
                        }
                        utf16.formIndex(after: &index)
                        offset += 1
                        if cur == quote { break }
                    }
                    stringRanges.append(NSRange(location: lineRange.location + strStart, length: offset - strStart))
                    continue
                }
                if unit == 0x23 || (allowsSemicolonComment && unit == 0x3B) {
                    commentStartOffset = offset
                    break
                }
                utf16.formIndex(after: &index)
                offset += 1
            }

            let activeLength = commentStartOffset ?? lineRange.length
            let activeRange = NSRange(location: lineRange.location, length: activeLength)

            if activeLength > 0 {
                if let sectionMatch = kvSectionRegex.firstMatch(in: source, range: activeRange) {
                    output.addAttributes([.foregroundColor: colors.keyword, .font: boldFont], range: sectionMatch.range)
                }
                if let keyMatch = kvKeyRegex.firstMatch(in: source, range: activeRange) {
                    output.addAttribute(.foregroundColor, value: colors.property, range: keyMatch.range(at: 1))
                }
                for numMatch in kvNumberRegex.matches(in: source, range: activeRange) {
                    output.addAttribute(.foregroundColor, value: colors.number, range: numMatch.range)
                }
            }

            for strRange in stringRanges {
                output.addAttribute(.foregroundColor, value: colors.string, range: strRange)
            }

            if let commentOffset = commentStartOffset {
                let commentRange = NSRange(
                    location: lineRange.location + commentOffset,
                    length: lineRange.length - commentOffset
                )
                output.addAttribute(.foregroundColor, value: colors.comment, range: commentRange)
            }
        }
    }

    // MARK: - Batch (.bat / .cmd)

    private static let batchStringRegex = try! NSRegularExpression(pattern: #""[^"\r\n]*""#)
    private static let batchVarRegex = try! NSRegularExpression(pattern: #"%[A-Za-z_][A-Za-z0-9_]*%|![A-Za-z_][A-Za-z0-9_]*!"#)
    private static let batchKeywordRegex = try! NSRegularExpression(pattern: #"\b(?:echo|set|if|else|for|in|do|call|goto|exit)\b"#, options: [.caseInsensitive])
    private static let batchCommentRegex = try! NSRegularExpression(pattern: #"^[ \t]*(?:REM\b|::).*$"#, options: [.caseInsensitive])

    private static func highlightBatch(
        source: String,
        output: NSMutableAttributedString,
        descriptor _: CodeLanguageDescriptor,
        colors: TokenColors,
        boldFont: NSFont
    ) {
        let ns = source as NSString
        ns.enumerateSubstrings(
            in: NSRange(location: 0, length: ns.length),
            options: [.byLines, .substringNotRequired]
        ) { _, lineRange, _, _ in
            guard lineRange.length > 0 else { return }
            if let commentMatch = batchCommentRegex.firstMatch(in: source, range: lineRange) {
                output.addAttribute(.foregroundColor, value: colors.comment, range: commentMatch.range)
                return
            }
            for match in batchKeywordRegex.matches(in: source, range: lineRange) {
                output.addAttributes([.foregroundColor: colors.keyword, .font: boldFont], range: match.range)
            }
            for match in batchVarRegex.matches(in: source, range: lineRange) {
                output.addAttribute(.foregroundColor, value: colors.property, range: match.range)
            }
            for match in batchStringRegex.matches(in: source, range: lineRange) {
                output.addAttribute(.foregroundColor, value: colors.string, range: match.range)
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
            } else if line == "+++" || line.hasPrefix("+++ ") || line == "---" || line.hasPrefix("--- ") || line.hasPrefix("diff ") || line.hasPrefix("index ") {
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

    private static let subtitleCueTimeRegex = try! NSRegularExpression(
        pattern: #"(?m)^(?:\d{2}:)?\d{2}:\d{2}[.,]\d{3}[ \t]*-->[ \t]*(?:\d{2}:)?\d{2}:\d{2}[.,]\d{3}.*$"#
    )
    private static let subtitleLRCTimeRegex = try! NSRegularExpression(
        pattern: #"\[\d{2}:\d{2}(?:[.:]\d{2,3})?\]"#
    )
    private static let subtitleSectionRegex = try! NSRegularExpression(
        pattern: #"(?m)^\[(?:Script Info|V4\+? Styles|Events|Fonts|Graphics)\]$"#
    )
    private static let subtitleVTTHeaderRegex = try! NSRegularExpression(
        pattern: #"(?m)^(?:WEBVTT|NOTE|STYLE|REGION)\b.*$"#
    )
    private static let subtitleASSFieldRegex = try! NSRegularExpression(
        pattern: #"(?m)^(Dialogue|Comment|Style|Format|Title|ScriptType|PlayResX|PlayResY):"#
    )
    private static let subtitleIndexRegex = try! NSRegularExpression(pattern: #"(?m)^\d+$"#)
    private static let subtitleInlineTagRegex = try! NSRegularExpression(
        pattern: #"</?[ibu][^>\r\n]*>|\{\\[^}\r\n]+\}"#
    )

    private static func highlightSubtitle(
        source: String,
        output: NSMutableAttributedString,
        colors: TokenColors,
        boldFont: NSFont
    ) {
        let ns = source as NSString
        let fullRange = NSRange(location: 0, length: ns.length)

        for match in subtitleIndexRegex.matches(in: source, range: fullRange) {
            output.addAttribute(.foregroundColor, value: colors.number, range: match.range)
        }
        for match in subtitleVTTHeaderRegex.matches(in: source, range: fullRange) {
            output.addAttributes([.foregroundColor: colors.keyword, .font: boldFont], range: match.range)
        }
        for match in subtitleSectionRegex.matches(in: source, range: fullRange) {
            output.addAttributes([.foregroundColor: colors.keyword, .font: boldFont], range: match.range)
        }
        for match in subtitleASSFieldRegex.matches(in: source, range: fullRange) {
            output.addAttribute(.foregroundColor, value: colors.property, range: match.range(at: 1))
        }
        for match in subtitleCueTimeRegex.matches(in: source, range: fullRange) {
            output.addAttributes([.foregroundColor: colors.property, .font: boldFont], range: match.range)
        }
        for match in subtitleLRCTimeRegex.matches(in: source, range: fullRange) {
            output.addAttribute(.foregroundColor, value: colors.number, range: match.range)
        }
        for match in subtitleInlineTagRegex.matches(in: source, range: fullRange) {
            output.addAttribute(.foregroundColor, value: colors.directive, range: match.range)
        }
    }

    private static let httpSeparatorRegex = try! NSRegularExpression(pattern: #"(?m)^###.*$"#)
    private static let httpCommentRegex = try! NSRegularExpression(pattern: #"(?m)^(?:#|//).*$"#)
    private static let httpMethodRegex = try! NSRegularExpression(
        pattern: #"(?m)^(GET|POST|PUT|PATCH|DELETE|HEAD|OPTIONS|TRACE|CONNECT)\b"#
    )
    private static let httpHeaderRegex = try! NSRegularExpression(pattern: #"(?m)^([A-Za-z0-9-]+):"#)
    private static let httpVariableRegex = try! NSRegularExpression(pattern: #"\{\{[^}\r\n]+\}\}"#)

    private static func highlightHTTP(
        source: String,
        output: NSMutableAttributedString,
        colors: TokenColors,
        boldFont: NSFont
    ) {
        let ns = source as NSString
        let fullRange = NSRange(location: 0, length: ns.length)

        for match in httpHeaderRegex.matches(in: source, range: fullRange) {
            output.addAttribute(.foregroundColor, value: colors.property, range: match.range(at: 1))
        }
        for match in httpMethodRegex.matches(in: source, range: fullRange) {
            output.addAttributes([.foregroundColor: colors.keyword, .font: boldFont], range: match.range(at: 1))
        }
        for match in httpVariableRegex.matches(in: source, range: fullRange) {
            output.addAttribute(.foregroundColor, value: colors.directive, range: match.range)
        }
        for match in httpCommentRegex.matches(in: source, range: fullRange) {
            output.addAttribute(.foregroundColor, value: colors.comment, range: match.range)
        }
        for match in httpSeparatorRegex.matches(in: source, range: fullRange) {
            output.addAttributes([.foregroundColor: colors.type, .font: boldFont], range: match.range)
        }
    }

    private static let latexCommandRegex = try! NSRegularExpression(pattern: #"\\[A-Za-z@]+\*?"#)
    private static let latexBibEntryRegex = try! NSRegularExpression(pattern: #"(?m)^@[A-Za-z]+\b"#)
    private static let latexInlineMathRegex = try! NSRegularExpression(pattern: #"(?<!\\)\$[^$\r\n]+?(?<!\\)\$"#)
    private static let latexCommentRegex = try! NSRegularExpression(pattern: #"(?m)(?<!\\)%.*$"#)

    private static func highlightLaTeX(
        source: String,
        output: NSMutableAttributedString,
        colors: TokenColors,
        boldFont: NSFont
    ) {
        let ns = source as NSString
        let fullRange = NSRange(location: 0, length: ns.length)

        // Linear scan for $$ ... $$ blocks + single-line $...$ to avoid quadratic backtracking.
        var searchLocation = 0
        while searchLocation < ns.length {
            let openRange = ns.range(of: "$$", range: NSRange(location: searchLocation, length: ns.length - searchLocation))
            guard openRange.location != NSNotFound else { break }
            if openRange.location > 0 && ns.character(at: openRange.location - 1) == 0x5C {
                searchLocation = openRange.location + 2
                continue
            }
            let afterOpen = openRange.location + 2
            let closeRange = ns.range(of: "$$", range: NSRange(location: afterOpen, length: ns.length - afterOpen))
            guard closeRange.location != NSNotFound else { break }
            let endLocation = closeRange.location + 2
            output.addAttribute(
                .foregroundColor,
                value: colors.string,
                range: NSRange(location: openRange.location, length: endLocation - openRange.location)
            )
            searchLocation = endLocation
        }

        for match in latexInlineMathRegex.matches(in: source, range: fullRange) {
            output.addAttribute(.foregroundColor, value: colors.string, range: match.range)
        }
        for match in latexCommandRegex.matches(in: source, range: fullRange) {
            output.addAttribute(.foregroundColor, value: colors.keyword, range: match.range)
        }
        for match in latexBibEntryRegex.matches(in: source, range: fullRange) {
            output.addAttributes([.foregroundColor: colors.type, .font: boldFont], range: match.range)
        }
        for match in latexCommentRegex.matches(in: source, range: fullRange) {
            output.addAttribute(.foregroundColor, value: colors.comment, range: match.range)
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
