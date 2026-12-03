//
//  MarkdownHTML.swift
//  md-preview
//

import CoreGraphics
import Foundation
import Markdown
import PreviewCore

// Pure string transforms — no UI state — so the whole namespace runs off
// the main actor. This lets MarkdownWebView.display dispatch the render
// to a concurrent task instead of stalling the main thread on large docs.
nonisolated enum MarkdownHTML {
    /// A vendor renderer's contribution to the document, split by insertion
    /// point so styles sit in `<head>` and vendor scripts sit at the end of
    /// `<body>` after the early populate hook.
    struct VendorEmission {
        var head: String = ""
        var body: String = ""
    }

    /// Layout of the rendered article column.
    enum ContentWidth {
        case centered
        case full
    }

    /// Native appearance supplied by hosts whose WebKit media-query result
    /// can disagree with the surface they render into (notably Quick Look).
    typealias ColorScheme = PreviewColorScheme

    /// Reader layout sits in its own element, winning the stylesheet cascade.
    static let readerLayoutStyleElementID = PreviewTypography.readerLayoutStyleElementID

    static let preferredPageWidth: CGFloat = PreviewTypography.preferredPageWidth
    static let contentColumnWidth = PreviewTypography.contentColumnWidth

    static let bodyFontFamily = PreviewTypography.bodyFontFamily
    static let codeFontFamily = PreviewTypography.codeFontFamily
    /// Body text: pure black on light, rather than the label's 85% ink; the
    /// system label color on dark.
    static let textColorCSS = "--text: light-dark(#000, -apple-system-label);"
    static let quoteIndentCSS = "--mdp-quote-indent: round(calc(1.5 * var(--mdp-body-em, 1em)), 1px);"
    static let bodyTextRenderingCSS = "text-rendering: optimizeLegibility; text-wrap: pretty;"
    static let codeBlockTypeCSS = "font-size: 0.9em; line-height: round(1.3em, 1px); text-wrap-style: auto;"
    static let bodyFontSize: CGFloat = PreviewTypography.bodyFontSize
    static let bodyLineHeight: CGFloat = PreviewTypography.bodyLineHeight
    static let pagePaddingTop: CGFloat = 32
    static let pagePaddingHorizontal: CGFloat = PreviewTypography.pagePaddingHorizontal
    static let pagePaddingBottom: CGFloat = 48
    static let sourceLineHeight = bodyFontSize * bodyLineHeight

    static let defaultPrintPointSize = 12
    static let printPageMarginTopPoints: CGFloat = 36
    static let printPageMarginSidePoints: CGFloat = 54
    static let printPageMarginBottomPoints: CGFloat = 43.2

    // Block margin-top tokens.
    static let paragraphSpacing = bodyFontSize * 0.8
    static let blankLineGap: CGFloat = 4
    static let quoteSpacing = bodyFontSize * 1.2
    static let mathSpacing = bodyFontSize * 1.2  // .math-display (1.2em)
    static let largeBlockSpacing = bodyFontSize * 1.6  // alerts, tables, mermaid
    static let hrSpacing = bodyFontSize * 0.8
    static let listItemSpacing = bodyFontSize * 0.2

    struct RenderedHTML: Sendable {
        let html: String
        let articleHTML: String
        let markdown: String?
        let containsMath: Bool
        let containsMermaid: Bool
        let containsCode: Bool
    }

    static let scrollOverrideCSS = """
    html { overflow-x: hidden !important; overflow-y: auto !important; overscroll-behavior-x: none; }
    body { overflow: visible !important; }
    /* Keep vertical gestures on the page: overflow-x:auto otherwise makes
       overflow-y:auto, and even 1px of article overflow can swallow a wheel gesture. */
    article.markdown-body { overflow-x: auto; overflow-y: hidden; overscroll-behavior-x: contain; overflow-wrap: anywhere; }
    article.markdown-body table { overflow-wrap: normal; }
    """

    struct FragmentRenderResult: Sendable {
        let html: String
        let containsMath: Bool
        let containsMermaid: Bool
        let containsCode: Bool
    }

    static func renderMarkdownFragment(
        _ markdown: String,
        sourceLineOffset: Int = 0,
        strictLineBreaks: Bool = StrictLineBreaksSetting.current,
        highlightsCode: Bool = true
    ) -> FragmentRenderResult {
        let footnotes = extractFootnotes(from: markdown)
        let math = extractMath(from: footnotes.markdown)
        let formatted = EscapingHTMLFormatter.format(
            math.processedMarkdown,
            sourceLineOffset: sourceLineOffset,
            sourceMarkdown: markdown,
            highlightsCode: highlightsCode,
            strictLineBreaks: strictLineBreaks
        )
        let mermaidResult = renderMermaidBlocks(in: formatted)
        let mathResult = renderMathBlocks(in: mermaidResult.html, with: math)
        let footnoteReferenceHTML = renderFootnoteReferences(in: mathResult.html, with: footnotes)
        let footnoteDefinitions = renderFootnoteDefinitions(
            footnotes,
            sourceLineOffset: sourceLineOffset,
            strictLineBreaks: strictLineBreaks,
            highlightsCode: highlightsCode
        )
        let combinedHTML = footnoteReferenceHTML + footnoteDefinitions.html
        let renderedBodyHTML = sourceMayNeedRTLDirection(markdown)
            ? injectRTLDirection(in: combinedHTML)
            : combinedHTML
        let containsMath = mathResult.containsMath || footnoteDefinitions.containsMath
        let containsMermaid = mermaidResult.containsMermaid || footnoteDefinitions.containsMermaid
        let containsCode = detectHighlightableCode(in: renderedBodyHTML)
        return FragmentRenderResult(
            html: renderedBodyHTML,
            containsMath: containsMath,
            containsMermaid: containsMermaid,
            containsCode: containsCode
        )
    }

    static func render(markdown: String,
                       allowsScroll: Bool = false,
                       assetBaseHref: String? = nil,
                       localAssetsBaseDirectory: URL? = nil,
                       contentWidth: ContentWidth = .centered,
                       colorScheme: ColorScheme? = nil,
                       documentFont: DocumentFontSetting = .current,
                       readerLayout: ReaderLayoutSetting = .current,
                       strictLineBreaks: Bool = StrictLineBreaksSetting.current,
                       textAlignment: TextAlignmentSetting = .current,
                       bottomClearance: Int = 0,
                       highlightsCode: Bool = true) -> RenderedHTML {
        let frontmatter = MarkdownFrontmatter.split(markdown)
        let body = frontmatter.body
        let sourceLineOffset = frontmatter.bodyLineOffset
        let fragment = renderMarkdownFragment(
            body,
            sourceLineOffset: sourceLineOffset,
            strictLineBreaks: strictLineBreaks,
            highlightsCode: highlightsCode
        )
        let frontmatterHTML: String
        if let raw = frontmatter.raw,
           let format = frontmatter.format {
            frontmatterHTML = renderFrontmatter(
                raw,
                format: format,
                sourceEndLine: sourceLineOffset
            )
        } else {
            frontmatterHTML = ""
        }
        let bodyHTML = frontmatterHTML + fragment.html
        return wrapDocument(
            bodyHTML: bodyHTML,
            source: markdown,
            containsMath: fragment.containsMath,
            containsMermaid: fragment.containsMermaid,
            containsCode: fragment.containsCode,
            allowsScroll: allowsScroll,
            assetBaseHref: assetBaseHref,
            localAssetsBaseDirectory: localAssetsBaseDirectory,
            contentWidth: contentWidth,
            colorScheme: colorScheme,
            documentFont: documentFont,
            readerLayout: readerLayout,
            textAlignment: textAlignment,
            bottomClearance: bottomClearance
        )
    }

    static func renderMermaidDocument(
        source: String,
        allowsScroll: Bool = true,
        colorScheme: ColorScheme? = nil,
        documentFont: DocumentFontSetting = .current,
        readerLayout: ReaderLayoutSetting = .current,
        textAlignment: TextAlignmentSetting = .current,
        bottomClearance: Int = 0
    ) -> RenderedHTML {
        let maxRun = longestBacktickRun(in: source)
        let fence = String(repeating: "`", count: max(3, maxRun + 1))
        let body = source.hasSuffix("\n") ? source : source + "\n"
        let fenced = "\(fence)mermaid\n\(body)\(fence)\n"
        let fragment = renderMarkdownFragment(fenced, strictLineBreaks: false, highlightsCode: false)
        let standaloneCSS = """
        .mermaid-figure {
            --mm-max-height: calc(100vh - 96px);
            margin-top: 0;
        }
        """
        return wrapDocument(
            bodyHTML: fragment.html,
            source: source,
            containsMath: fragment.containsMath,
            containsMermaid: fragment.containsMermaid,
            containsCode: false,
            allowsScroll: allowsScroll,
            contentWidth: .full,
            colorScheme: colorScheme,
            documentFont: documentFont,
            readerLayout: readerLayout,
            textAlignment: textAlignment,
            bottomClearance: bottomClearance,
            extraCSS: standaloneCSS
        )
    }

    static func longestBacktickRun(in text: String) -> Int {
        var longest = 0
        var current = 0
        for ch in text {
            if ch == "`" {
                current += 1
                if current > longest { longest = current }
            } else {
                current = 0
            }
        }
        return longest
    }

    static func makeCSPNonce() -> String {
        var rng = SystemRandomNumberGenerator()
        let hi = rng.next()
        let lo = rng.next()
        return String(format: "%016llx%016llx", hi, lo)
    }

    static func wrapDocument(
        bodyHTML: String,
        source: String? = nil,
        containsMath: Bool,
        containsMermaid: Bool,
        containsCode: Bool,
        allowsScroll: Bool = false,
        assetBaseHref: String? = nil,
        localAssetsBaseDirectory: URL? = nil,
        contentWidth: ContentWidth = .centered,
        colorScheme: ColorScheme? = nil,
        documentFont: DocumentFontSetting = .current,
        readerLayout: ReaderLayoutSetting = .current,
        textAlignment: TextAlignmentSetting = .current,
        bottomClearance: Int = 0,
        extraCSS: String = ""
    ) -> RenderedHTML {
        let inlinedBodyHTML: String
        if let localAssetsBaseDirectory {
            inlinedBodyHTML = InlineLocalAssets.inliningRelativeImages(
                in: bodyHTML,
                baseDirectory: localAssetsBaseDirectory
            )
        } else {
            inlinedBodyHTML = bodyHTML
        }

        let scrollOverride = allowsScroll ? "<style>\n\(scrollOverrideCSS)\n</style>" : ""
        let contentWidthOverride: String
        switch contentWidth {
        case .centered:
            contentWidthOverride = ""
        case .full:
            contentWidthOverride = """
            <style>
            article.markdown-body { max-width: none; }
            </style>
            """
        }
        let documentFontOverride = """
        <style>
        :root {
            --mdp-doc-font: \(documentFont.fontFamily);
            --mdp-code-font-size: \(documentFont.codeFontSize);
        }
        </style>
        """
        let readerLayoutBlock = """
        <style id="\(readerLayoutStyleElementID)">\(readerLayout.pageCSS)</style>
        """

        let baseTag = assetBaseHref.map {
            let escaped = $0
                .replacingOccurrences(of: "&", with: "&amp;")
                .replacingOccurrences(of: "\"", with: "&quot;")
            return "<base href=\"\(escaped)\">"
        } ?? ""
        let cspNonce = makeCSPNonce()
        let sanitizerBlock = dompurifyScriptTag(nonce: cspNonce)
        let mathBlock = containsMath ? katexHead(nonce: cspNonce) : VendorEmission()
        let mermaidBlock = containsMermaid ? mermaidScript(nonce: cspNonce) : VendorEmission()
        let highlightBlock = containsCode ? highlightHead(nonce: cspNonce) : VendorEmission()
        let earlyPopulate = "<script nonce=\"\(cspNonce)\">window.MdPreview && MdPreview.populateNow && MdPreview.populateNow();</script>"
        let bodyParts = [earlyPopulate, mathBlock.body, mermaidBlock.body, highlightBlock.body]
            .filter { !$0.isEmpty }
        let bodyScripts = bodyParts.isEmpty ? "" : "\n" + bodyParts.joined(separator: "\n")

        let sourceBlock: String
        if let source {
            sourceBlock = """
            <script nonce="\(cspNonce)">window.MdPreview = window.MdPreview || {}; window.MdPreview.source = \(jsonSafeScriptLiteral(source));</script>
            """
        } else {
            sourceBlock = ""
        }
        let colorSchemeAttribute = colorScheme.map {
            " data-mdp-color-scheme=\"\($0.rawValue)\""
        } ?? ""
        let clearanceBlock = CopyButtonClearance.styleBlock(vertical: bottomClearance)
        let extraStyleBlock = extraCSS.isEmpty ? "" : "<style>\n\(extraCSS)\n</style>"
        let jsonBody = jsonSafeScriptLiteral(inlinedBodyHTML)
        let html = """
        <!DOCTYPE html>
        <html\(colorSchemeAttribute)>
        <head>
        <meta charset="UTF-8">
        <meta http-equiv="Content-Security-Policy" content="default-src 'none'; img-src data:; style-src 'unsafe-inline'; script-src 'nonce-\(cspNonce)'; font-src data:;">
        <meta name="viewport" content="width=device-width, initial-scale=1.0">
        \(baseTag)
        <style>\(stylesheet)</style>
        \(clearanceBlock)
        \(scrollOverride)
        \(contentWidthOverride)
        \(documentFontOverride)
        \(readerLayoutBlock)
        \(textAlignment.styleBlock)
        \(extraStyleBlock)
        \(sanitizerBlock)
        \(hostBridgeScriptTag(nonce: cspNonce))
        \(sourceBlock)
        \(mathBlock.head)
        \(mermaidBlock.head)
        \(highlightBlock.head)
        </head>
        <body>
        <article class="markdown-body"></article>
        <script id="md-article-source" type="application/json">\(jsonBody)</script>\(bodyScripts)
        </body>
        </html>
        """
        return RenderedHTML(
            html: html,
            articleHTML: inlinedBodyHTML,
            markdown: source,
            containsMath: containsMath,
            containsMermaid: containsMermaid,
            containsCode: containsCode
        )
    }
}
