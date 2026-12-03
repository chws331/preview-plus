//
//  NotebookHTMLRenderer.swift
//  MarkdownQuickLook
//
//  Renders Jupyter Notebook (.ipynb) JSON into self-contained HTML reusing
//  MarkdownHTML's Highlight.js, KaTeX, Pele/Mermaid, and DOMPurify pipeline.
//

import Foundation
import PreviewCore

nonisolated enum NotebookHTMLRenderer {
    private static let maxCells = 300
    private static let maxOutputsPerCell = 50
    private static let maxOutputChars = 64_000
    private static let maxHTMLOutputChars = 256_000
    private static let cumulativeImageByteCap = 8 * 1024 * 1024

    private static let ansiEscapeRegex: NSRegularExpression = {
        // swiftlint:disable:next force_try
        try! NSRegularExpression(pattern: #"\u001B\[[0-9;?]*[A-Za-z]"#)
    }()

    static func render(
        data: Data,
        allowsScroll: Bool = true,
        colorScheme: MarkdownHTML.ColorScheme? = nil,
        documentFont: DocumentFontSetting = .current,
        readerLayout: ReaderLayoutSetting = .current,
        strictLineBreaks: Bool = StrictLineBreaksSetting.current,
        textAlignment: TextAlignmentSetting = .current,
        bottomClearance: Int = 0,
        localAssetsBaseDirectory: URL? = nil
    ) throws -> MarkdownHTML.RenderedHTML {
        let payload = data.starts(with: [0xEF, 0xBB, 0xBF]) ? Data(data.dropFirst(3)) : data
        guard let root = try JSONSerialization.jsonObject(with: payload) as? [String: Any] else {
            throw CocoaError(.fileReadCorruptFile)
        }

        let rawCells: [[String: Any]]
        if let v4Cells = root["cells"] as? [[String: Any]] {
            rawCells = v4Cells
        } else if let worksheets = root["worksheets"] as? [[String: Any]],
                  let v3Cells = worksheets.first?["cells"] as? [[String: Any]] {
            rawCells = v3Cells
        } else {
            throw CocoaError(.fileReadCorruptFile)
        }

        let metadata = root["metadata"] as? [String: Any] ?? [:]
        let kernelspec = metadata["kernelspec"] as? [String: Any] ?? [:]
        let languageInfo = metadata["language_info"] as? [String: Any] ?? [:]

        let rawLanguage = (kernelspec["language"] as? String)
            ?? (languageInfo["name"] as? String)
            ?? "python"
        let codeLanguage = sanitizeLanguageIdentifier(rawLanguage)
        let kernelDisplayName = (kernelspec["display_name"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
        let headerTitle = (kernelDisplayName?.isEmpty == false ? kernelDisplayName! : codeLanguage.uppercased())

        var containsMath = false
        var containsMermaid = false
        var containsCode = false
        var remainingImageBytes = cumulativeImageByteCap

        let summaryText = String.localizedStringWithFormat(
            PreviewPreferencesStore.localizedCore("%d cells", comment: "Notebook cell count"),
            rawCells.count
        )
        var bodyHTML = """
        <header class="nb-header">
        <span class="nb-kernel-badge">\(MarkdownHTML.htmlEscape(headerTitle))</span>
        <span class="nb-cell-summary">\(MarkdownHTML.htmlEscape(summaryText))</span>
        </header>
        """

        let visibleCells = rawCells.prefix(maxCells)
        for cell in visibleCells {
            let cellType = (cell["cell_type"] as? String ?? "code").lowercased()
            let sourceText = joinTextField(cell["source"] ?? cell["input"])

            switch cellType {
            case "markdown":
                let resolvedMarkdown = resolveAttachments(
                    in: sourceText,
                    attachments: cell["attachments"] as? [String: Any],
                    remainingImageBytes: &remainingImageBytes
                )
                let fragment = MarkdownHTML.renderMarkdownFragment(
                    resolvedMarkdown,
                    strictLineBreaks: strictLineBreaks,
                    highlightsCode: true
                )
                containsMath = containsMath || fragment.containsMath
                containsMermaid = containsMermaid || fragment.containsMermaid
                containsCode = containsCode || fragment.containsCode
                bodyHTML += """
                <section class="nb-cell nb-cell-markdown">
                \(fragment.html)
                </section>
                """

            case "raw":
                bodyHTML += """
                <section class="nb-cell nb-cell-raw">
                <pre class="nb-raw" data-mdp-plain-output="1"><code data-hljs-done="1">\(MarkdownHTML.htmlEscape(sourceText))</code></pre>
                </section>
                """

            default:
                let execCount = executionPromptLabel(for: cell["execution_count"] ?? cell["prompt_number"])
                let maxRun = MarkdownHTML.longestBacktickRun(in: sourceText)
                let fence = String(repeating: "`", count: max(3, maxRun + 1))
                let trimmedBody = sourceText.hasSuffix("\n") ? sourceText : sourceText + "\n"
                let fencedSource = "\(fence)\(codeLanguage)\n\(trimmedBody)\(fence)\n"
                let codeFragment = MarkdownHTML.renderMarkdownFragment(
                    fencedSource,
                    strictLineBreaks: false,
                    highlightsCode: true
                )
                containsCode = containsCode || codeFragment.containsCode

                var outputsHTML = ""
                if let outputs = cell["outputs"] as? [[String: Any]], !outputs.isEmpty {
                    var renderedOutputs: [String] = []
                    for output in outputs.prefix(maxOutputsPerCell) {
                        let rendered = renderOutput(
                            output,
                            strictLineBreaks: strictLineBreaks,
                            remainingImageBytes: &remainingImageBytes,
                            containsMath: &containsMath,
                            containsMermaid: &containsMermaid,
                            containsCode: &containsCode
                        )
                        if !rendered.isEmpty {
                            renderedOutputs.append(rendered)
                        }
                    }
                    if !renderedOutputs.isEmpty {
                        outputsHTML = """
                        <div class="nb-outputs">
                        \(renderedOutputs.joined(separator: "\n"))
                        </div>
                        """
                    }
                }

                bodyHTML += """
                <section class="nb-cell nb-cell-code">
                <div class="nb-prompt">\(MarkdownHTML.htmlEscape(execCount))</div>
                <div class="nb-cell-body">
                \(codeFragment.html)
                \(outputsHTML)
                </div>
                </section>
                """
            }
        }

        if rawCells.count > maxCells {
            let truncatedText = String.localizedStringWithFormat(
                PreviewPreferencesStore.localizedCore(
                    "Showing first %1$d of %2$d cells.",
                    comment: "Notebook truncated cell banner"
                ),
                maxCells,
                rawCells.count
            )
            bodyHTML += """
            <div class="nb-truncated-note">\(MarkdownHTML.htmlEscape(truncatedText))</div>
            """
        }

        return MarkdownHTML.wrapDocument(
            bodyHTML: bodyHTML,
            source: nil,
            containsMath: containsMath,
            containsMermaid: containsMermaid,
            containsCode: containsCode,
            allowsScroll: allowsScroll,
            localAssetsBaseDirectory: localAssetsBaseDirectory,
            contentWidth: .centered,
            colorScheme: colorScheme,
            documentFont: documentFont,
            readerLayout: readerLayout,
            textAlignment: textAlignment,
            bottomClearance: bottomClearance,
            extraCSS: notebookCSS
        )
    }

    // MARK: - Output Rendering

    private static func renderOutput(
        _ output: [String: Any],
        strictLineBreaks: Bool,
        remainingImageBytes: inout Int,
        containsMath: inout Bool,
        containsMermaid: inout Bool,
        containsCode: inout Bool
    ) -> String {
        let outputType = (output["output_type"] as? String ?? "").lowercased()

        switch outputType {
        case "stream":
            let streamName = (output["name"] as? String ?? "stdout").lowercased()
            let text = boundedText(stripANSI(joinTextField(output["text"])))
            guard !text.isEmpty else { return "" }
            let cls = streamName == "stderr" ? "nb-stream nb-stream-stderr" : "nb-stream nb-stream-stdout"
            return "<pre class=\"\(cls)\" data-mdp-plain-output=\"1\"><code data-hljs-done=\"1\">\(MarkdownHTML.htmlEscape(text))</code></pre>"

        case "error":
            let ename = output["ename"] as? String ?? "Error"
            let evalue = output["evalue"] as? String ?? ""
            let tracebackLines = (output["traceback"] as? [String] ?? []).map(stripANSI)
            let combined: String
            if tracebackLines.isEmpty {
                combined = evalue.isEmpty ? ename : "\(ename): \(evalue)"
            } else {
                combined = tracebackLines.joined(separator: "\n")
            }
            return "<pre class=\"nb-error\" data-mdp-plain-output=\"1\"><code data-hljs-done=\"1\">\(MarkdownHTML.htmlEscape(boundedText(combined)))</code></pre>"

        case "execute_result", "display_data", "pyout", "display":
            let dataDict = output["data"] as? [String: Any] ?? output
            return renderMimeBundle(
                dataDict,
                strictLineBreaks: strictLineBreaks,
                remainingImageBytes: &remainingImageBytes,
                containsMath: &containsMath,
                containsMermaid: &containsMermaid,
                containsCode: &containsCode
            )

        default:
            return ""
        }
    }

    private static func renderMimeBundle(
        _ data: [String: Any],
        strictLineBreaks: Bool,
        remainingImageBytes: inout Int,
        containsMath: inout Bool,
        containsMermaid: inout Bool,
        containsCode: inout Bool
    ) -> String {
        let rasterMimes = ["image/png", "image/jpeg", "image/gif", "image/webp"]
        for mime in rasterMimes {
            if let raw = data[mime] {
                let cleaned = joinTextField(raw)
                    .components(separatedBy: .whitespacesAndNewlines)
                    .joined()
                if isValidBase64(cleaned), cleaned.utf8.count <= remainingImageBytes {
                    remainingImageBytes -= cleaned.utf8.count
                    let alt = MarkdownHTML.htmlEscape(
                        PreviewPreferencesStore.localizedCore(
                            "Notebook output image",
                            comment: "Notebook output image accessibility label"
                        )
                    )
                    return "<div class=\"nb-output-image\"><img src=\"data:\(mime);base64,\(cleaned)\" alt=\"\(alt)\"></div>"
                }
            }
        }

        if let svgRaw = data["image/svg+xml"] {
            let svgText = joinTextField(svgRaw)
            if !svgText.isEmpty,
               let svgData = svgText.data(using: .utf8),
               svgData.count <= remainingImageBytes {
                remainingImageBytes -= svgData.count
                let encoded = svgData.base64EncodedString()
                let alt = MarkdownHTML.htmlEscape(
                    PreviewPreferencesStore.localizedCore(
                        "Notebook SVG output",
                        comment: "Notebook SVG output accessibility label"
                    )
                )
                return "<div class=\"nb-output-image\"><img src=\"data:image/svg+xml;base64,\(encoded)\" alt=\"\(alt)\"></div>"
            }
        }

        var oversizedHTMLFallback: String?
        if let htmlRaw = data["text/html"] {
            let html = joinTextField(htmlRaw)
            if !html.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                if html.count <= maxHTMLOutputChars {
                    return "<div class=\"nb-output-html\">\(html)</div>"
                }
                oversizedHTMLFallback = html
            }
        }

        if let latexRaw = data["text/latex"] {
            let latex = joinTextField(latexRaw).trimmingCharacters(in: .whitespacesAndNewlines)
            if !latex.isEmpty {
                let wrapped: String
                if latex.hasPrefix("$$") || latex.hasPrefix("\\[") || latex.hasPrefix("$") {
                    wrapped = latex
                } else {
                    wrapped = "$$\n\(latex)\n$$"
                }
                let fragment = MarkdownHTML.renderMarkdownFragment(
                    wrapped,
                    strictLineBreaks: strictLineBreaks,
                    highlightsCode: false
                )
                containsMath = containsMath || fragment.containsMath
                return "<div class=\"nb-output-latex\">\(fragment.html)</div>"
            }
        }

        if let mdRaw = data["text/markdown"] {
            let md = joinTextField(mdRaw)
            if !md.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                let fragment = MarkdownHTML.renderMarkdownFragment(
                    md,
                    strictLineBreaks: strictLineBreaks,
                    highlightsCode: true
                )
                containsMath = containsMath || fragment.containsMath
                containsMermaid = containsMermaid || fragment.containsMermaid
                containsCode = containsCode || fragment.containsCode
                return "<div class=\"nb-output-markdown\">\(fragment.html)</div>"
            }
        }

        if let textRaw = data["text/plain"] ?? data["text"] {
            let text = boundedText(stripANSI(joinTextField(textRaw)))
            if !text.isEmpty {
                return "<pre class=\"nb-output-text\" data-mdp-plain-output=\"1\"><code data-hljs-done=\"1\">\(MarkdownHTML.htmlEscape(text))</code></pre>"
            }
        }

        if let oversizedHTMLFallback {
            let text = boundedText(oversizedHTMLFallback)
            return "<pre class=\"nb-output-text\" data-mdp-plain-output=\"1\"><code data-hljs-done=\"1\">\(MarkdownHTML.htmlEscape(text))</code></pre>"
        }

        return ""
    }

    // MARK: - Helpers

    private static func resolveAttachments(
        in markdown: String,
        attachments: [String: Any]?,
        remainingImageBytes: inout Int
    ) -> String {
        guard let attachments, !attachments.isEmpty, markdown.contains("attachment:") else {
            return markdown
        }

        var result = markdown
        for (name, value) in attachments.sorted(by: { $0.key.count > $1.key.count }) {
            let target = "attachment:\(name)"
            guard result.contains(target), let mimeDict = value as? [String: Any] else {
                continue
            }

            var replaced = false
            for mime in ["image/png", "image/jpeg", "image/gif", "image/webp"] {
                guard let raw = mimeDict[mime] else { continue }
                let cleaned = joinTextField(raw)
                    .components(separatedBy: .whitespacesAndNewlines)
                    .joined()
                guard isValidBase64(cleaned), cleaned.utf8.count <= remainingImageBytes else {
                    continue
                }
                let dataURI = "data:\(mime);base64,\(cleaned)"
                result = replaceBoundedOccurrences(
                    of: target,
                    with: dataURI,
                    in: result,
                    unitByteCost: cleaned.utf8.count,
                    remainingImageBytes: &remainingImageBytes
                )
                replaced = true
                break
            }

            if !replaced, let svgRaw = mimeDict["image/svg+xml"] {
                let svgText = joinTextField(svgRaw)
                if !svgText.isEmpty,
                   let svgData = svgText.data(using: .utf8),
                   svgData.count <= remainingImageBytes {
                    let dataURI = "data:image/svg+xml;base64,\(svgData.base64EncodedString())"
                    result = replaceBoundedOccurrences(
                        of: target,
                        with: dataURI,
                        in: result,
                        unitByteCost: svgData.count,
                        remainingImageBytes: &remainingImageBytes
                    )
                }
            }
        }
        return result
    }

    private static func replaceBoundedOccurrences(
        of target: String,
        with replacement: String,
        in source: String,
        unitByteCost: Int,
        remainingImageBytes: inout Int
    ) -> String {
        guard unitByteCost <= remainingImageBytes, source.contains(target) else {
            return source
        }
        var output = ""
        output.reserveCapacity(source.count)
        var cursor = source.startIndex
        while let match = source.range(of: target, range: cursor..<source.endIndex) {
            output.append(contentsOf: source[cursor..<match.lowerBound])
            if unitByteCost <= remainingImageBytes {
                remainingImageBytes -= unitByteCost
                output.append(replacement)
            } else {
                output.append(contentsOf: source[match])
            }
            cursor = match.upperBound
        }
        output.append(contentsOf: source[cursor...])
        return output
    }

    private static func joinTextField(_ value: Any?) -> String {
        if let str = value as? String {
            return str
        }
        if let lines = value as? [String] {
            return lines.joined()
        }
        if let anyArray = value as? [Any] {
            return anyArray.compactMap { $0 as? String }.joined()
        }
        return ""
    }

    private static func executionPromptLabel(for value: Any?) -> String {
        if let num = value as? NSNumber {
            if CFGetTypeID(num) == CFBooleanGetTypeID() {
                return "In [ ]:"
            }
            return "In [\(num.intValue)]:"
        }
        if let num = value as? Int {
            return "In [\(num)]:"
        }
        return "In [ ]:"
    }

    private static func sanitizeLanguageIdentifier(_ raw: String) -> String {
        let lower = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let filtered = lower.filter { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "_" || $0 == "+" || $0 == "-") }
        return filtered.isEmpty ? "python" : filtered
    }

    private static func stripANSI(_ text: String) -> String {
        guard text.contains("\u{1B}") else { return text }
        let ns = text as NSString
        return ansiEscapeRegex.stringByReplacingMatches(
            in: text,
            range: NSRange(location: 0, length: ns.length),
            withTemplate: ""
        )
    }

    private static func boundedText(_ text: String) -> String {
        if text.count <= maxOutputChars {
            return text
        }
        let suffix = PreviewPreferencesStore.localizedCore(
            "… [truncated]",
            comment: "Notebook truncated output indicator"
        )
        return String(text.prefix(maxOutputChars)) + "\n" + suffix
    }

    private static func isValidBase64(_ text: String) -> Bool {
        guard !text.isEmpty else { return false }
        return text.utf8.allSatisfy { byte in
            (byte >= 0x41 && byte <= 0x5A)
                || (byte >= 0x61 && byte <= 0x7A)
                || (byte >= 0x30 && byte <= 0x39)
                || byte == 0x2B
                || byte == 0x2F
                || byte == 0x3D
        }
    }

    private static let notebookCSS = """
    .nb-header {
        display: flex;
        align-items: center;
        gap: 10px;
        margin: 0 0 18px;
        padding-bottom: 12px;
        border-bottom: 1px solid var(--grid);
    }
    .nb-kernel-badge {
        display: inline-block;
        padding: 2px 8px;
        border-radius: 5px;
        font-family: \(MarkdownHTML.codeFontFamily);
        font-size: 0.78em;
        font-weight: 600;
        background: color-mix(in srgb, var(--link) 14%, transparent);
        color: var(--link);
    }
    .nb-cell-summary {
        font-size: 0.85em;
        color: var(--secondary);
    }
    .nb-cell {
        margin-top: 16px;
    }
    .nb-cell-code {
        display: grid;
        grid-template-columns: 62px minmax(0, 1fr);
        gap: 10px;
        align-items: start;
    }
    .nb-prompt {
        padding-top: 14px;
        font-family: \(MarkdownHTML.codeFontFamily);
        font-size: 0.78em;
        font-weight: 600;
        color: var(--secondary);
        text-align: right;
        white-space: nowrap;
        user-select: none;
    }
    .nb-cell-body {
        min-width: 0;
    }
    .nb-cell-body > .md-code-wrap,
    .nb-cell-body > pre {
        margin-top: 0;
    }
    .nb-outputs {
        margin-top: 8px;
        padding-left: 12px;
        border-left: 2px solid var(--grid);
        display: flex;
        flex-direction: column;
        gap: 8px;
    }
    .nb-stream,
    .nb-error,
    .nb-output-text,
    .nb-raw {
        margin: 0;
        padding: 10px 12px;
        font-size: 0.86em;
    }
    .nb-stream-stderr,
    .nb-error {
        border-color: color-mix(in srgb, var(--hl-string) 38%, transparent);
        background: color-mix(in srgb, var(--hl-string) 8%, var(--code-bg));
    }
    .nb-output-image img {
        max-width: 100%;
        height: auto;
        border-radius: 6px;
    }
    .nb-output-html {
        overflow-x: auto;
        font-size: 0.92em;
    }
    .nb-output-html table {
        margin-top: 0;
    }
    .nb-truncated-note {
        margin-top: 20px;
        padding: 8px 12px;
        border-radius: 6px;
        background: var(--code-bg);
        color: var(--secondary);
        font-size: 0.85em;
    }
    @media (max-width: 560px) {
        .nb-cell-code {
            grid-template-columns: minmax(0, 1fr);
        }
        .nb-prompt {
            padding-top: 0;
            text-align: left;
        }
    }
    """
}
