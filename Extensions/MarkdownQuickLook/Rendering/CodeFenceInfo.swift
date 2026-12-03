//
//  CodeFenceInfo.swift
//  md-preview
//

import Foundation

/// Parsed components of a CommonMark fenced code block info string.
///
/// CommonMark trims the info string of surrounding whitespace; by convention
/// its first whitespace-separated token is the language identifier and
/// anything after is implementation-defined metadata (e.g. a mermaid diagram
/// name, GFM `title="foo.ts"`).
nonisolated struct CodeFenceInfo: Equatable {
    /// First whitespace-separated token of the info string, lowercased.
    /// Empty when the info string is missing or whitespace-only.
    let language: String

    /// Remainder of the info string after the language word, with surrounding
    /// whitespace trimmed. Empty when there is no metadata.
    let metadata: String

    /// Language identifier passed to the read-mode highlighter.
    ///
    /// CodeMirror treats these common shell fence names as one shell grammar,
    /// while highlight.js reserves `shell` and `console` for transcript-style
    /// input. Normalize them so read and edit mode parse the same source as
    /// shell code.
    var highlightLanguage: String {
        switch language {
        case "shell", "sh", "zsh", "console":
            return "bash"
        default:
            return language
        }
    }

    init(rawInfoString: String?) {
        guard let raw = rawInfoString else {
            self.language = ""
            self.metadata = ""
            return
        }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let split = trimmed.firstIndex(where: { $0.isWhitespace }) else {
            self.language = trimmed.lowercased()
            self.metadata = ""
            return
        }
        self.language = trimmed[..<split].lowercased()
        self.metadata = trimmed[split...]
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

/// Conservative content-based detection used only when a fence has no info
/// string. Explicit fence languages always remain the source of truth.
nonisolated enum CodeFenceLanguageDetector {
    private static func compile(_ pattern: String) -> NSRegularExpression {
        // swiftlint:disable:next force_try
        try! NSRegularExpression(pattern: pattern, options: [.caseInsensitive])
    }

    private static let bashShebangRegex = compile(#"(?m)^#!.*\b(?:ba)?sh\b|^\s*\$\s+"#)
    private static let htmlRegex = compile(#"(?m)^\s*(?:<!DOCTYPE\s+html|<html\b|<(?:div|span|section|article)\b)"#)
    private static let hclRegex = compile(#"(?m)\b(?:resource|data|provider|variable|module)\s+"[\w-]+"(?:\s+"[\w-]+")?\s*\{|\bterraform\s*\{"#)
    private static let swiftRegex = compile(#"\b(?:import\s+Foundation|func\s+\w+\s*\(|@main)\b|\b(?:let|var)\s+\w+\s*:\s*(?:String|Int|Bool|Double|Float)\b"#)
    private static let cppRegex = compile(#"(?m)^\s*(?:#\s*include\s*<iostream>|(?:using\s+namespace\s+std|std::\w+|(?:cout|cin)\s*(?:<<|>>))\b)"#)
    private static let cRegex = compile(#"(?m)^\s*(?:#\s*include\s*[<"](?:assert|ctype|errno|float|inttypes|limits|math|setjmp|signal|stdarg|stdbool|stddef|stdint|stdio|stdlib|string|time)\.h[>"]|(?:int|void)\s+main\s*\([^)]*\)\s*\{)"#)
    private static let pythonRegex = compile(#"(?m)^\s*(?:async\s+)?def\s+\w+\s*\(|^\s*from\s+\w+[\w.]*\s+import\b|^\s*class\s+\w+\s*[:(]"#)
    private static let sqlStartRegex = compile(#"\b(?:SELECT|INSERT|UPDATE|DELETE|CREATE\s+(?:TABLE|VIEW|INDEX)|WITH)\b"#)
    private static let sqlClauseRegex = compile(#"\b(?:FROM|INTO|WHERE|AS)\b"#)
    private static let cssBlockRegex = compile(#"(?m)(?:^|\n)\s*(?:[#.]?[A-Za-z][\w-]*)\s*\{[^{}:]*:[^{}]*\}"#)
    private static let cssAtRuleRegex = compile(#"@(?:media|keyframes|supports)\b"#)
    private static let jsVarRegex = compile(#"(?m)^\s*(?:const|let|var)\s+[A-Za-z_$][\w$]*\s*(?::[^=\n]+)?\s*="#)
    private static let jsSyntaxRegex = compile(#"\b(?:function\s+\w+\s*\(|console\.(?:log|error|warn)|=>)"#)
    private static let yamlRegex = compile(#"(?m)^\s*(?:[-A-Za-z_][\w-]*):\s*(?:[^:#\n]|$)"#)
    private static let bashCommandRegex = compile(#"(?m)^\s*(?:echo|printf|export|source|cd|mkdir|rm|cp|mv)\s+"#)

    static func detect(_ source: String) -> String? {
        let text = source.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }

        if matches(bashShebangRegex, in: text) {
            return "bash"
        }
        if (text.hasPrefix("{") && text.hasSuffix("}"))
            || (text.hasPrefix("[") && text.hasSuffix("]")),
           let data = text.data(using: .utf8),
           (try? JSONSerialization.jsonObject(with: data)) != nil {
            return "json"
        }
        if matches(htmlRegex, in: text) {
            return "html"
        }
        if matches(hclRegex, in: text) {
            return "hcl"
        }
        if matches(swiftRegex, in: text) {
            return "swift"
        }
        if matches(cppRegex, in: text) {
            return "cpp"
        }
        if matches(cRegex, in: text) {
            return "c"
        }
        if matches(pythonRegex, in: text) {
            return "python"
        }
        if matchesSQL(text) {
            return "sql"
        }
        if matches(cssBlockRegex, in: text) || matches(cssAtRuleRegex, in: text) {
            return "css"
        }
        if matches(jsVarRegex, in: text) || matches(jsSyntaxRegex, in: text) {
            return "javascript"
        }
        if matches(yamlRegex, in: text) && !text.contains("{") && !text.contains(";") {
            return "yaml"
        }
        if matches(bashCommandRegex, in: text) {
            return "bash"
        }
        return nil
    }

    private static func matchesSQL(_ source: String) -> Bool {
        let nsSource = source as NSString
        let fullRange = NSRange(location: 0, length: nsSource.length)
        guard let startMatch = sqlStartRegex.firstMatch(in: source, range: fullRange) else {
            return false
        }
        let suffixStart = NSMaxRange(startMatch.range)
        guard suffixStart < nsSource.length else { return false }
        let suffixRange = NSRange(location: suffixStart, length: nsSource.length - suffixStart)
        return sqlClauseRegex.firstMatch(in: source, range: suffixRange) != nil
    }

    private static func matches(_ regex: NSRegularExpression, in source: String) -> Bool {
        let nsSource = source as NSString
        return regex.firstMatch(in: source, range: NSRange(location: 0, length: nsSource.length)) != nil
    }
}
