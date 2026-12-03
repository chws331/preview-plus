//
//  MarkdownHTML+KaTeX.swift
//  md-preview
//
//  KaTeX, DOMPurify, and morphdom vendor emission.
//

import Foundation
import PreviewCore

// `nonisolated` matters: the targets default to MainActor isolation, and
// rendering runs off the main actor.
nonisolated extension MarkdownHTML {
    private static func katexFallbackScript(nonce: String?) -> String {
        let nonceAttr = nonce.map { " nonce=\"\($0)\"" } ?? ""
        return """
        <script\(nonceAttr)>
        window.addEventListener('load', () => {
            document.querySelectorAll('.math').forEach((node) => {
                node.classList.add('math-error');
                node.textContent = \(javaScriptStringLiteral(
                    PreviewPreferencesStore.localizedCore(
                        "KaTeX renderer is unavailable.\n\n",
                        comment: "Math rendering error"
                    )
                )) + node.textContent;
            });
        });
        </script>
        """
    }

    /// Shared by reading mode and the editor, including error handling.
    static let mathElementRenderer = """
    function renderMathElement(el, tex, display) {
        try {
            katex.render(tex, el, {
                displayMode: display,
                throwOnError: false,
                output: 'htmlAndMathml',
                maxSize: 20,
                trust: false
            });
        } catch (err) {
            el.classList.add('math-error');
            el.textContent = String((err && err.message) || err);
        }
        el.dataset.mathDone = '1';
    }
    """

    /// JS body of `function renderMath()`.
    private static let katexRenderMathBody = """
    \(mathElementRenderer)
    function renderMath() {
        document.querySelectorAll('.math').forEach((el) => {
            if (el.dataset.mathDone === '1') return;
            const tex = el.textContent;
            const display = el.classList.contains('math-display');
            // Pre-render source, stashed so MdPreview.update can pair
            // unchanged math with its finished output during DOM diffs.
            el.__mdSrc = tex;
            renderMathElement(el, tex, display);
        });
        window.dispatchEvent(new Event('md-preview-math-rendered'));
    }
    """

    /// Bundled vendor JS escaped for inline `<script>` embedding, or nil when missing.
    private static func bundledVendorScriptSource(_ name: String, subdir: String) -> String? {
        guard let js = bundledVendorResource(name, ext: "js", subdir: subdir) else {
            return nil
        }
        return js.replacingOccurrences(of: "</script", with: "<\\/script", options: [.caseInsensitive])
    }

    private static func scriptTag(source: String?, nonce: String?) -> String {
        guard let source else { return "" }
        let nonceAttr = nonce.map { " nonce=\"\($0)\"" } ?? ""
        return "<script\(nonceAttr)>\(source)</script>"
    }

    private static let cachedKatexCSS: String = {
        bundledVendorResource("katex.min", ext: "css", subdir: "Vendor/KaTeX") ?? ""
    }()
    private static let cachedKatexScriptSource: String? = bundledVendorScriptSource("katex.min", subdir: "Vendor/KaTeX")
    private static let cachedCopyTexScriptSource: String? = bundledVendorScriptSource("copy-tex.min", subdir: "Vendor/KaTeX")
    private static let cachedDompurifySource: String? = bundledVendorScriptSource("purify.min", subdir: "Vendor/DOMPurify")

    /// Inline DOMPurify so the bootstrap can call `DOMPurify.sanitize` before
    /// the first article ever reaches `innerHTML`. Emitted ahead of the host
    /// bridge so the sanitizer is defined by the time `MdPreview.update` runs.
    /// If the vendored file is missing (developer setup error), this is empty
    /// and the bootstrap's `sanitize()` fails closed — rendering an empty
    /// article rather than shipping unsanitized HTML.
    /// Cached: bundle contents are immutable for the process lifetime, and
    /// `render()` runs on every display, so the disk read happens once.
    static let dompurifyBlock = scriptTag(source: cachedDompurifySource, nonce: nil)

    static func dompurifyScriptTag(nonce: String?) -> String {
        scriptTag(source: cachedDompurifySource, nonce: nonce)
    }

    static var katexHead: VendorEmission {
        katexHead(nonce: nil)
    }

    static func katexHead(nonce: String?) -> VendorEmission {
        let katexTag = scriptTag(source: cachedKatexScriptSource, nonce: nonce)
        guard !katexTag.isEmpty else {
            return VendorEmission(head: katexFallbackScript(nonce: nonce))
        }

        let nonceAttr = nonce.map { " nonce=\"\($0)\"" } ?? ""
        let initScript = """
        <script\(nonceAttr)>
        (function() {
            \(katexRenderMathBody)
            if (window.MdPreview && window.MdPreview.registerReapplier) {
                window.MdPreview.registerReapplier(renderMath);
            }
            if (document.readyState === 'loading') {
                document.addEventListener('DOMContentLoaded', renderMath, { once: true });
            } else {
                renderMath();
            }
        })();
        </script>
        """
        let copyTexTag = scriptTag(source: cachedCopyTexScriptSource, nonce: nonce)

        return VendorEmission(
            head: "<style>\(cachedKatexCSS)</style>",
            body: """
            \(katexTag)
            \(initScript)
            \(copyTexTag)
            """
        )
    }
}
