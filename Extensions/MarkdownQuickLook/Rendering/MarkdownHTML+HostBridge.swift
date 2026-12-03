//
//  MarkdownHTML+HostBridge.swift
//  md-preview
//
//  The MdPreview JS bootstrap injected into every rendered page.
//

import Foundation
import PreviewCore

// `nonisolated` matters: the targets default to MainActor isolation, and
// rendering runs off the main actor.
nonisolated extension MarkdownHTML {
    #if DEBUG
    private static let perfBridgeScript = """
    const perfT0 = (typeof performance !== 'undefined' && performance.now)
        ? performance.now() : 0;
    function perfNow() {
        return (typeof performance !== 'undefined' && performance.now)
            ? performance.now() - perfT0 : 0;
    }
    function perfLog(label, detail) {
        const dt = perfNow().toFixed(1);
        if (window.console && console.debug) {
            console.debug('[mdp-perf +' + dt + 'ms] ' + label + (detail !== undefined ? ' ' + detail : ''));
        }
    }
    window.MdPreviewPerf = { now: perfNow, log: perfLog, t0: perfT0 };
    perfLog('script eval');

    if (typeof PerformanceObserver === 'function') {
        try {
            const seen = new Set();
            const po = new PerformanceObserver((list) => {
                for (const entry of list.getEntries()) {
                    perfLog('paint:' + entry.name, entry.startTime.toFixed(1) + 'ms');
                    seen.add(entry.name);
                }
                if (seen.has('first-contentful-paint')) po.disconnect();
            });
            po.observe({ type: 'paint', buffered: true });
        } catch (e) {}
    }
    """
    #else
    private static let perfBridgeScript = """
    function perfNow() {
        return (typeof performance !== 'undefined' && performance.now)
            ? performance.now() : 0;
    }
    function perfLog() {}
    window.MdPreviewPerf = { now: perfNow, log: perfLog };
    """
    #endif

    /// The code block header's icons, as the shapes of a 24-unit, 1.6-stroke
    /// line icon.
    static let codeIconShapes: [String: String] = [
        "copy": #"<rect x="4" y="8" width="12" height="13" rx="3"/><path d="M8 8V6a3 3 0 0 1 3-3h6a3 3 0 0 1 3 3v9a3 3 0 0 1-3 3h-1"/>"#,
        "check": #"<path d="m5 12 4 4L19 6"/>"#,
        "wrap": #"<path d="M4 6h16M4 11h12a4 4 0 0 1 0 8h-5m3-3-3 3 3 3M4 16h3"/>"#,
        "unwrap": #"<path d="M4 6h16M4 12h16m-4-4 4 4-4 4M4 18h7"/>"#,
    ]

    /// The opening tag of a line icon in the code block header's stroke.
    static func lineIconSVGOpen(stroke: String = "currentColor") -> String {
        #"<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" width="16" height="16" fill="none" stroke="\#(stroke)" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">"#
    }

    private static let codeIconShapesJS: String = {
        let entries = codeIconShapes.sorted { $0.key < $1.key }
            .map { "\($0.key): \(javaScriptStringLiteral($0.value))" }
        return "{ " + entries.joined(separator: ", ") + " }"
    }()

    static let codeBlockScript: String = """
        function enableCodeBlocks(labels, copyText) {
            const codeIconShapes = \(codeIconShapesJS);
            const codeIcon = (kind) => \(javaScriptStringLiteral(lineIconSVGOpen())) + codeIconShapes[kind] + '</svg>';

            function decorateCodeBlocks(root = document) {
                root.querySelectorAll('pre > code').forEach((code) => {
                    const pre = code.parentElement;
                    if (!pre || pre.hasAttribute('data-mdp-plain-output') || pre.dataset.copyButtonReady === '1') return;
                    pre.dataset.copyButtonReady = '1';

                    // Wrap pre in a positioned container so the header stays
                    // pinned regardless of horizontal scroll inside pre.
                    const wrap = document.createElement('div');
                    wrap.className = 'md-code-wrap';
                    pre.parentNode.insertBefore(wrap, pre);
                    wrap.appendChild(pre);

                    const header = document.createElement('div');
                    header.className = 'md-code-header';
                    const language = document.createElement('span');
                    language.className = 'md-code-language';
                    language.textContent = pre.dataset.codeLanguage || 'text';
                    header.appendChild(language);
                    const actions = document.createElement('span');
                    actions.className = 'md-code-actions';
                    header.appendChild(actions);
                    const toggle = document.createElement('button');
                    toggle.type = 'button';
                    toggle.className = 'md-code-action md-code-toggle-wrap';
                    toggle.innerHTML = codeIcon('wrap');
                    toggle.title = labels.wrapCode;
                    toggle.setAttribute('aria-label', toggle.title);
                    toggle.setAttribute('aria-pressed', 'false');
                    actions.appendChild(toggle);
                    const button = document.createElement('button');
                    button.type = 'button';
                    button.className = 'md-code-action md-code-copy';
                    button.innerHTML = codeIcon('copy');
                    button.title = labels.copyCode;
                    button.setAttribute('aria-label', labels.copyCode);
                    actions.appendChild(button);
                    wrap.insertBefore(header, pre);
                });
            }

            async function copyCodeBlock(button) {
                const code = button.closest('.md-code-wrap')?.querySelector('pre > code');
                if (!code || !(await copyText(code.textContent || '', code))) return;
                button.innerHTML = codeIcon('check');
                button.title = labels.codeCopied;
                button.setAttribute('aria-label', labels.codeCopied);
                button.classList.add('is-copied');
                clearTimeout(button.__mdCopyTimer);
                button.__mdCopyTimer = setTimeout(() => {
                    button.innerHTML = codeIcon('copy');
                    button.title = labels.copyCode;
                    button.setAttribute('aria-label', labels.copyCode);
                    button.classList.remove('is-copied');
                }, 1100);
            }

            document.addEventListener('click', (event) => {
                const toggle = event.target.closest('.md-code-toggle-wrap');
                if (toggle) {
                    event.preventDefault();
                    event.stopPropagation();
                    const wrapped = toggle.closest('.md-code-wrap').classList.toggle('is-wrapped');
                    toggle.setAttribute('aria-pressed', String(wrapped));
                    toggle.title = wrapped ? labels.unwrapCode : labels.wrapCode;
                    toggle.innerHTML = codeIcon(wrapped ? 'unwrap' : 'wrap');
                    return;
                }
                const button = event.target.closest('.md-code-copy');
                if (!button) return;
                event.preventDefault();
                event.stopPropagation();
                copyCodeBlock(button);
            });

            return decorateCodeBlocks;
        }
    """

    /// The code block header's words, for `enableCodeBlocks`.
    static let codeBlockMessagesJS = """
    {
        wrapCode: \(javaScriptStringLiteral(PreviewPreferencesStore.localizedCore("Wrap code", comment: "Code block wrap button"))),
        unwrapCode: \(javaScriptStringLiteral(PreviewPreferencesStore.localizedCore("Unwrap code", comment: "Code block unwrap button"))),
        copyCode: \(javaScriptStringLiteral(PreviewPreferencesStore.localizedCore("Copy code", comment: "Code block copy button accessibility label"))),
        codeCopied: \(javaScriptStringLiteral(PreviewPreferencesStore.localizedCore("Code copied", comment: "Code block copy confirmation accessibility label")))
    }
    """

    /// Copy as Markdown: maps a selection back to the Markdown source through
    /// the blocks' `data-source-*` lines.
    static let markdownSelectionScript: String = """
        let sourceLineCache = null;
        function sourceLines() {
            const source = window.MdPreview.source;
            if (typeof source !== 'string') return null;
            if (!sourceLineCache || sourceLineCache.source !== source) {
                sourceLineCache = { source, lines: source.split('\\n') };
            }
            return sourceLineCache.lines;
        }
        function sourceSpan(block) {
            const start = Number(block.dataset.sourceStart || block.dataset.sourceLine);
            const end = Number(block.dataset.sourceEnd || block.dataset.sourceLine);
            return Number.isInteger(start) && Number.isInteger(end) && start > 0 && end >= start
                ? { start, end } : null;
        }
        function coversBlockEdge(range, block, edge) {
            const probe = document.createRange();
            probe.selectNodeContents(block);
            if (edge === 'start') probe.setEnd(range.startContainer, range.startOffset);
            else probe.setStart(range.endContainer, range.endOffset);
            return probe.toString().trim() === '';
        }
        function selectedTextWithin(range, block) {
            const clipped = document.createRange();
            clipped.selectNodeContents(block);
            if (clipped.compareBoundaryPoints(Range.START_TO_START, range) < 0) {
                clipped.setStart(range.startContainer, range.startOffset);
            }
            if (clipped.compareBoundaryPoints(Range.END_TO_END, range) > 0) {
                clipped.setEnd(range.endContainer, range.endOffset);
            }
            return clipped.toString();
        }
        function markdownForSelection(selection) {
            selection = selection || window.getSelection();
            const lines = sourceLines();
            if (!lines || !selection || selection.rangeCount !== 1) return null;
            const range = selection.getRangeAt(0);
            if (range.collapsed) return null;
            const article = document.querySelector('.markdown-body');
            if (!article || !range.intersectsNode(article)) return null;
            let startBlock = null, endBlock = null, first = null, last = null;
            for (const block of article.querySelectorAll('[data-source-line]')) {
                if (!range.intersectsNode(block)) continue;
                const span = sourceSpan(block);
                if (!span) continue;
                if (!first || span.start <= first.start) { first = span; startBlock = block; }
                if (!last || span.end >= last.end) { last = span; endBlock = block; }
            }
            if (!startBlock || !endBlock) return null;
            if (last.end < first.start) return null;
            const slice = (from, to) => lines.slice(from - 1, to).join('\\n');
            const startWhole = coversBlockEdge(range, startBlock, 'start');
            const endWhole = coversBlockEdge(range, endBlock, 'end');
            if (startWhole && coversBlockEdge(range, article, 'start')) first = { start: 1, end: first.end };
            if (endWhole && coversBlockEdge(range, article, 'end')) last = { start: last.start, end: lines.length };
            if (startBlock === endBlock || startBlock.contains(endBlock) || endBlock.contains(startBlock)) {
                if (!startWhole || !endWhole) return null;
                return slice(Math.min(first.start, last.start), Math.max(first.end, last.end));
            }
            if (last.start <= first.end) return null;
            const parts = [];
            parts.push(startWhole ? slice(first.start, first.end) : selectedTextWithin(range, startBlock));
            if (last.start > first.end + 1) parts.push(slice(first.end + 1, last.start - 1));
            parts.push(endWhole ? slice(last.start, last.end) : selectedTextWithin(range, endBlock));
            return parts.join('\\n');
        }
    """

    private static func escapeRegexLiteral(_ string: String) -> String {
        let meta: Set<Character> = ["\\", "^", "$", ".", "|", "?", "*", "+", "(", ")", "[", "]", "{", "}", "/", "-"]
        var escaped = ""
        escaped.reserveCapacity(string.count)
        for ch in string {
            if meta.contains(ch) {
                escaped.append("\\")
            }
            escaped.append(ch)
        }
        return escaped
    }

    private static let blockedSchemeRegexPattern: String = {
        ExternalLinkPolicy.blockedSchemes
            .map(escapeRegexLiteral)
            .joined(separator: "|")
    }()

    static let hostBridgeScriptBody: String = """
    (() => {
        \(perfBridgeScript)

        // Controls injected into the article. Copying leaves them out.
        const MD_CHROME_SELECTOR = '.md-code-header, .mermaid-hud';

        \(codeBlockScript)

        function selectionFragment(selection) {
            const fragment = document.createDocumentFragment();
            for (let i = 0; i < selection.rangeCount; i += 1) {
                fragment.appendChild(selection.getRangeAt(i).cloneContents());
            }
            const buttons = fragment.querySelectorAll(MD_CHROME_SELECTOR);
            buttons.forEach((button) => button.remove());
            return { fragment, removedButtons: buttons.length > 0 };
        }

        \(markdownSelectionScript)

        function plainTextFromFragment(fragment) {
            const div = document.createElement('div');
            div.appendChild(fragment.cloneNode(true));
            return div.innerText || div.textContent || '';
        }

        function htmlFromFragment(fragment) {
            const div = document.createElement('div');
            div.appendChild(fragment.cloneNode(true));
            return div.innerHTML;
        }

        async function copyCodeText(text, code) {
            let copied = false;
            try {
                const handler = window.webkit?.messageHandlers?.mdPreviewCopyCode;
                if (handler) {
                    handler.postMessage(text);
                    copied = true;
                }
            } catch (e) {}
            if (!copied && navigator.clipboard && navigator.clipboard.writeText) {
                try {
                    await navigator.clipboard.writeText(text);
                    copied = true;
                } catch (e) {}
            }
            if (!copied) {
                try {
                    const selection = getSelection();
                    const saved = selection && selection.rangeCount
                        ? selection.getRangeAt(0).cloneRange() : null;
                    const range = document.createRange();
                    range.selectNodeContents(code);
                    selection.removeAllRanges();
                    selection.addRange(range);
                    copied = document.execCommand('copy');
                    selection.removeAllRanges();
                    if (saved) selection.addRange(saved);
                } catch (e) {}
            }
            return copied;
        }
        const decorateCodeBlocks = enableCodeBlocks(\(codeBlockMessagesJS), copyCodeText);

        window.addEventListener('copy', (event) => {
            const selection = window.getSelection();
            if (!selection || selection.rangeCount === 0 || !event.clipboardData) return;
            const { fragment, removedButtons } = selectionFragment(selection);
            const markdown = markdownForSelection(selection);
            if (markdown !== null) {
                event.clipboardData.setData('text/plain', markdown);
                event.clipboardData.setData('text/html', htmlFromFragment(fragment));
                event.preventDefault();
                return;
            }
            if (event.defaultPrevented) return;
            if (!removedButtons) return;
            event.clipboardData.setData('text/plain', plainTextFromFragment(fragment));
            event.clipboardData.setData('text/html', htmlFromFragment(fragment));
            event.preventDefault();
        });

        if (typeof DOMPurify !== 'undefined' && DOMPurify.addHook) {
            const blockedLinkScheme = /^(?:\(blockedSchemeRegexPattern)):/i;
            const externalLinkScheme = /^[a-z][a-z0-9+.-]*:/i;
            DOMPurify.addHook('uponSanitizeAttribute', (node, data) => {
                if (node.namespaceURI === 'http://www.w3.org/1999/xhtml'
                    && node.nodeName === 'A' && data.attrName === 'href'
                    && externalLinkScheme.test(data.attrValue)
                    && !blockedLinkScheme.test(data.attrValue)) {
                    data.forceKeepAttr = true;
                }
            });
        }
        const SANITIZE_CONFIG = {
            FORBID_TAGS: ['style', 'form', 'iframe', 'object',
                          'embed', 'meta', 'link', 'base', 'textarea', 'xmp'],
            FORBID_ATTR: ['style'],
            ADD_ATTR: ['target'],
            SANITIZE_NAMED_PROPS: true,
            ALLOWED_URI_REGEXP: /^(?:(?:(?:f|ht)tps?|mailto|tel|callto|sms|cid|xmpp|matrix):|data:image\\/(?:png|apng|jpeg|jpg|gif|webp|svg\\+xml|bmp|ico|x-icon|tiff|tif|avif|heic|heif|icns|x-icns|jxl);base64,|[^a-z]|[a-z+.\\-]+(?:[^a-z+.\\-:]|$))/i
        };
        function sanitize(html) {
            if (typeof html !== 'string') return '';
            if (typeof DOMPurify === 'undefined' || !DOMPurify.sanitize) {
                if (window.console && console.error) {
                    console.error('[md-preview] DOMPurify not loaded; refusing to render article.');
                }
                return '';
            }
            return DOMPurify.sanitize(html, SANITIZE_CONFIG);
        }

        const reappliers = [];
        window.MdPreview = window.MdPreview || {};
        window.MdPreview.copyText = copyCodeText;
        window.MdPreview.registerReapplier = (fn) => {
            if (typeof fn === 'function') reappliers.push(fn);
        };
        window.MdPreview.markdownForSelection = markdownForSelection;

        reappliers.push(() => {
            document.querySelectorAll('.task-list-item-checkbox').forEach((box) => {
                box.disabled = true;
            });
        });

        window.MdPreview.update = (articleHTML, opts) => {
            if (opts && typeof opts.source === 'string') {
                window.MdPreview.source = opts.source;
            }
            const article = document.querySelector('.markdown-body');
            if (!article) return;
            article.innerHTML = sanitize(articleHTML);
            if (articleHTML) {
                decorateCodeBlocks();
                for (const fn of reappliers) {
                    try { fn(); } catch (e) {}
                }
            }
        };

        function populateFromTemplate() {
            const tmpl = document.getElementById('md-article-source');
            if (!tmpl) return;
            let html = '';
            try {
                html = JSON.parse(tmpl.textContent || '""');
            } catch (e) {}
            window.MdPreview.update(html);
            tmpl.remove();
        }
        window.MdPreview.populateNow = populateFromTemplate;

        function start() {
            perfLog('start (DOM ready)');
            populateFromTemplate();
            decorateCodeBlocks();
        }

        if (document.readyState === 'loading') {
            document.addEventListener('DOMContentLoaded', start, { once: true });
        } else {
            start();
        }
    })();
    """

    static let hostBridgeScript: String = "<script>\n\(hostBridgeScriptBody)\n</script>"

    static func hostBridgeScriptTag(nonce: String?) -> String {
        let nonceAttr = nonce.map { " nonce=\"\($0)\"" } ?? ""
        return "<script\(nonceAttr)>\n\(hostBridgeScriptBody)\n</script>"
    }
}
