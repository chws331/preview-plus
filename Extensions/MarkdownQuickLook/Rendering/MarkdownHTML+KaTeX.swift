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
    private static let katexFallbackScript = """
    <script>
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

    /// Shared by reading mode and the editor, including error handling.
    static let mathElementRenderer = """
    function renderMathElement(el, tex, display) {
        try {
            katex.render(tex, el, {
                displayMode: display,
                throwOnError: false,
                output: 'htmlAndMathml'
            });
        } catch (err) {
            el.classList.add('math-error');
            el.textContent = String((err && err.message) || err);
        }
        el.dataset.mathDone = '1';
    }
    """

    /// JS body of `function renderMath()`. Shared between inline and lazy
    /// modes — only the surrounding wiring (immediate run vs. deferred-on-load)
    /// differs.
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

    /// Bundled vendor JS as an inline `<script>` block, or empty when the
    /// resource is missing so callers fail soft. The `</script` escape is the
    /// one correctness-sensitive step of inlining — keep it here, in one place.
    private static func bundledVendorScriptTag(_ name: String, subdir: String) -> String {
        guard let js = bundledVendorResource(name, ext: "js", subdir: subdir) else {
            return ""
        }
        let safeJS = js.replacingOccurrences(of: "</script", with: "<\\/script", options: [.caseInsensitive])
        return "<script>\(safeJS)</script>"
    }

    private static let cachedKatexCSS: String = {
        bundledVendorResource("katex.min", ext: "css", subdir: "Vendor/KaTeX") ?? ""
    }()
    private static let cachedKatexScriptTag: String = bundledVendorScriptTag("katex.min", subdir: "Vendor/KaTeX")
    private static let cachedCopyTexScriptTag: String = bundledVendorScriptTag("copy-tex.min", subdir: "Vendor/KaTeX")

    /// Inline DOMPurify so the bootstrap can call `DOMPurify.sanitize` before
    /// the first article ever reaches `innerHTML`. Emitted ahead of the host
    /// bridge so the sanitizer is defined by the time `MdPreview.update` runs.
    /// If the vendored file is missing (developer setup error), this is empty
    /// and the bootstrap's `sanitize()` fails closed — rendering an empty
    /// article rather than shipping unsanitized HTML.
    /// Cached: bundle contents are immutable for the process lifetime, and
    /// `render()` runs on every display, so the disk read happens once.
    static let dompurifyBlock = bundledVendorScriptTag("purify.min", subdir: "Vendor/DOMPurify")

    static func katexHead(mode: VendorLoading) -> VendorEmission {
        guard !cachedKatexScriptTag.isEmpty else {
            return VendorEmission(head: katexFallbackScript)
        }

        let initScript = """
        <script>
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

        switch mode {
        case .inline:
            return VendorEmission(
                head: "<style>\(cachedKatexCSS)</style>",
                body: """
                \(cachedKatexScriptTag)
                \(initScript)
                \(cachedCopyTexScriptTag)
                """
            )
        }
    }
}
