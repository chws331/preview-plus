//
//  MarkdownHTML+Mermaid.swift
//  md-preview
//
//  Mermaid diagram rendering and vendor emission.
//

import Foundation
import PreviewCore

// `nonisolated` matters: the targets default to MainActor isolation, and
// rendering runs off the main actor.
nonisolated extension MarkdownHTML {
    // MARK: - Mermaid

    struct MermaidRenderResult {
        let html: String
        let containsMermaid: Bool
    }

    private static let mermaidRegex: NSRegularExpression = {
        // swiftlint:disable:next force_try
        try! NSRegularExpression(
            pattern: #"<pre\b([^>]*)>\s*<code\b[^>]*class="[^"]*\blanguage-mermaid\b[^"]*"[^>]*>([\s\S]*?)</code>\s*</pre>"#
        )
    }()

    static func renderMermaidBlocks(in html: String) -> MermaidRenderResult {
        guard html.contains("language-mermaid") else {
            return MermaidRenderResult(html: html, containsMermaid: false)
        }
        let nsHTML = html as NSString
        let matches = mermaidRegex.matches(
            in: html,
            range: NSRange(location: 0, length: nsHTML.length)
        )
        guard !matches.isEmpty else {
            return MermaidRenderResult(html: html, containsMermaid: false)
        }

        var rendered = ""
        rendered.reserveCapacity(html.count)
        var cursor = 0
        let diagramLabel = htmlEscape(PreviewPreferencesStore.localizedCore("Mermaid diagram", comment: "Mermaid diagram accessibility label"))
        let zoomOut = htmlEscape(PreviewPreferencesStore.localizedCore("Zoom Out", comment: "Mermaid diagram control"))
        let resetZoom = htmlEscape(PreviewPreferencesStore.localizedCore("Reset zoom", comment: "Mermaid diagram control"))
        let zoomIn = htmlEscape(PreviewPreferencesStore.localizedCore("Zoom In", comment: "Mermaid diagram control"))
        let copy = htmlEscape(PreviewPreferencesStore.localizedCore("Copy", comment: "Mermaid diagram copy button"))
        for match in matches {
            rendered += nsHTML.substring(with: NSRange(
                location: cursor,
                length: match.range.location - cursor
            ))
            let sourceAttributes = nsHTML.substring(with: match.range(at: 1))
            let diagram = nsHTML.substring(with: match.range(at: 2))
            rendered += """
            <figure\(sourceAttributes) class="mermaid-figure" tabindex="0" role="img" aria-label="\(diagramLabel)">
            <div class="mermaid-stage"><div class="mermaid">\(diagram)</div></div>
            <div class="mermaid-hud" aria-hidden="true">
            <div class="mermaid-hud-group mermaid-hud-zoom">
            <button type="button" class="mermaid-hud-btn" data-mm-act="out" tabindex="-1" aria-label="\(zoomOut)"></button>
            <button type="button" class="mermaid-hud-btn mermaid-hud-level" data-mm-act="reset" tabindex="-1" aria-label="\(resetZoom)">100%</button>
            <button type="button" class="mermaid-hud-btn" data-mm-act="in" tabindex="-1" aria-label="\(zoomIn)"></button>
            </div>
            <div class="mermaid-hud-group mermaid-hud-actions">
            <button type="button" class="mermaid-hud-btn mermaid-hud-copy" data-mm-act="copy" tabindex="-1" aria-label="\(copy)" title="\(copy)"></button>
            </div>
            </div>
            </figure>
            """
            cursor = match.range.location + match.range.length
        }
        rendered += nsHTML.substring(from: cursor)
        return MermaidRenderResult(html: rendered, containsMermaid: true)
    }

    /// Localized diagram messages, shared by the preview wiring and the editor
    /// widget so both modes say the same thing. Errors come from PeleError's
    /// code and position, since Pele's own message is English only.
    static let diagramMessagesJS = """
    {
        errors: {
            'unsupported-diagram': \(javaScriptStringLiteral(PreviewPreferencesStore.localizedCore("This diagram type is not supported.", comment: "Mermaid diagram error"))),
            syntax: \(javaScriptStringLiteral(PreviewPreferencesStore.localizedCore("The diagram has a syntax error.", comment: "Mermaid diagram error"))),
            semantic: \(javaScriptStringLiteral(PreviewPreferencesStore.localizedCore("The diagram is not valid.", comment: "Mermaid diagram error"))),
            limit: \(javaScriptStringLiteral(PreviewPreferencesStore.localizedCore("The diagram is too large to draw.", comment: "Mermaid diagram error")))
        },
        generic: \(javaScriptStringLiteral(PreviewPreferencesStore.localizedCore("The diagram could not be drawn.", comment: "Mermaid diagram error"))),
        position: \(javaScriptStringLiteral(PreviewPreferencesStore.localizedCore("Line %d, column %d", comment: "Position of a Mermaid diagram error: line, then column"))),
        empty: \(javaScriptStringLiteral(PreviewPreferencesStore.localizedCore("This diagram is empty.", comment: "Shown for a Mermaid code block with no source"))),
        unavailable: \(javaScriptStringLiteral(PreviewPreferencesStore.localizedCore("Mermaid renderer is unavailable.\n\n", comment: "Mermaid rendering error"))).trim(),
        zoomOut: \(javaScriptStringLiteral(PreviewPreferencesStore.localizedCore("Zoom Out", comment: "Mermaid diagram control"))),
        zoomIn: \(javaScriptStringLiteral(PreviewPreferencesStore.localizedCore("Zoom In", comment: "Mermaid diagram control"))),
        resetZoom: \(javaScriptStringLiteral(PreviewPreferencesStore.localizedCore("Reset zoom", comment: "Mermaid diagram control"))),
        copy: \(javaScriptStringLiteral(PreviewPreferencesStore.localizedCore("Copy", comment: "Mermaid diagram copy button"))),
        copied: \(javaScriptStringLiteral(PreviewPreferencesStore.localizedCore("Copied", comment: "Mermaid diagram copy confirmation")))
    }
    """

    /// `(err) => message` for a PeleError, reading `messages` (diagramMessagesJS)
    /// from the enclosing scope. Translations order the numbers positionally.
    static let diagramErrorMessageJS = """
    (err) => {
        const summary = (err && messages.errors[err.code]) || messages.generic;
        if (!(err && err.line > 0)) return summary;
        return summary + ' ' + messages.position
            .replace(/%(1\\$)?d/, String(err.line))
            .replace(/%(2\\$)?d/, String(err.column));
    }
    """

    /// Marks every figure that is not drawn yet with the localized
    /// "renderer unavailable" message above its source. Used when the bundle
    /// is missing, and when a lazy bundle never arrives before an export.
    /// The source is kept, so a bundle that arrives later still draws it.
    /// Internal so SPM helper tests can drive a late load.
    static let markUndrawnFiguresJS = """
    document.querySelectorAll('.mermaid-figure').forEach((figure) => {
        const node = figure.querySelector('.mermaid');
        if (!node || node.dataset.mmDone === '1' || figure.classList.contains('mermaid-error')) return;
        figure.classList.add('mermaid-error');
        node.__mdSrc = node.textContent;
        node.dataset.mmUnavailable = '1';
        // Same layout as showError: no trailing line break under the source.
        node.textContent = \(javaScriptStringLiteral(
            PreviewPreferencesStore.localizedCore(
                "Mermaid renderer is unavailable.\n\n",
                comment: "Mermaid rendering error"
            )
        )) + node.__mdSrc.replace(/\\s+$/, '');
    });
    """

    private static func mermaidFallbackScript(nonce: String?) -> String {
        let nonceAttr = nonce.map { " nonce=\"\($0)\"" } ?? ""
        return """
        <script\(nonceAttr)>
        window.addEventListener('load', () => {
            \(markUndrawnFiguresJS)
        });
        </script>
        """
    }

    /// Mermaid render, pan/zoom, HUD and popup wiring, as the app runs it:
    /// `mermaidWiringFunction` with the app's own messages. Assumes the `pele`
    /// global has been (or will be) defined by the time DOMContentLoaded
    /// fires — true for both inline vendor `<script>` and `<script defer
    /// src=...>` delivery, since `defer` scripts run before DOMContentLoaded.
    /// Internal so SPM helper tests can drive the real bootstrap path (with a
    /// stub `pele` + message host).
    static let mermaidInitWiring = """
    (\(mermaidWiringFunction))(\(diagramMessagesJS), async (text) => (await window.MdPreview?.copyText?.(text)) === true)
    """

    /// `(messages, copyText) => { bootstrap }`: the wiring, taking
    /// its words in the shape of `diagramMessagesJS` and `copyText(text)`
    /// resolving to whether the text reached the clipboard (the app passes
    /// the code blocks' own).
    static let mermaidWiringFunction = """
    (messages, copyText) => {
            const states = new WeakMap();
            const renderOptions = \(diagramRenderOptionsJS);
            const errorMessage = \(diagramErrorMessageJS);
            const genericError = messages.generic;
            const emptyDiagram = messages.empty;
            let renderCount = 0;

            // pele.render is synchronous, so a batch draws in one pass and
            // announces itself once after drawing.
            // The options are copied once per batch: copying reads the body's
            // style, which would otherwise flush per figure after each insert.
            function renderFigures(figures) {
                const options = Object.assign({}, renderOptions);
                for (const figure of figures) renderOne(figure, options);
                window.dispatchEvent(new Event('md-preview-mermaid-rendered'));
            }

            // A failed figure counts as done while its source is unchanged
            // and the error message is never parsed as a diagram.
            function showError(figure, node, message) {
                const source = node.__mdSrc.replace(/\\s+$/, '');
                node.textContent = source ? message + '\\n\\n' + source : message;
                node.dataset.mmDone = '1';
                figure.classList.add('mermaid-error');
            }

            function renderOne(figure, batchOptions) {
                const node = figure.querySelector('.mermaid');
                if (!node || node.dataset.mmDone === '1') return;
                node.__mdSrc = node.textContent;
                if (!node.__mdSrc.trim()) {
                    showError(figure, node, emptyDiagram);
                    figure.classList.add('mermaid-empty');
                    return;
                }
                let svg;
                try {
                    // A unique prefix keeps each diagram's accessible title and
                    // description IDs apart.
                    const options = Object.assign({ idPrefix: 'mdp-diagram-' + (++renderCount) + '-' }, batchOptions);
                    const rawSVG = pele.render(node.__mdSrc, options).svg;
                    node.innerHTML = (typeof DOMPurify !== 'undefined' && DOMPurify.sanitize)
                        ? DOMPurify.sanitize(rawSVG, { USE_PROFILES: { svg: true, svgFilters: true } })
                        : '';
                    svg = node.querySelector('svg');
                } catch (err) {
                    showError(figure, node, errorMessage(err));
                    return;
                }
                if (!svg) {
                    showError(figure, node, genericError);
                    return;
                }
                node.dataset.mmDone = '1';
                attachZoom(figure, svg);
            }

            function attachZoom(figure, svg) {
                // Normalize sizing: prefer viewBox, drop intrinsic width/height.
                let vbW, vbH;
                const vb = svg.viewBox && svg.viewBox.baseVal;
                if (vb && vb.width && vb.height) {
                    vbW = vb.width; vbH = vb.height;
                } else {
                    vbW = parseFloat(svg.getAttribute('width')) || svg.getBBox().width || 1;
                    vbH = parseFloat(svg.getAttribute('height')) || svg.getBBox().height || 1;
                    svg.setAttribute('viewBox', '0 0 ' + vbW + ' ' + vbH);
                }
                svg.removeAttribute('width');
                svg.removeAttribute('height');
                svg.setAttribute('preserveAspectRatio', 'xMidYMid meet');
                svg.style.width = '100%';
                svg.style.height = '100%';
                const surface = svg.parentElement || svg;
                surface.style.transformOrigin = '0 0';

                // Stable layout: figure claims height from the diagram's aspect ratio,
                // capped by max-height so massive diagrams don't push the page.
                if (vbW > 0 && vbH > 0) {
                    figure.style.setProperty('--mm-aspect', vbW + ' / ' + vbH);
                    figure.style.setProperty('--mm-height', vbH + 'px');
                }

                const state = {
                    tx: 0, ty: 0, scale: 1, min: 0.25, max: 8,
                    rect: null, raf: 0, dragging: false,
                    lastX: 0, lastY: 0, surface,
                    vbW, vbH, svg
                };
                states.set(figure, state);

                figure.addEventListener('wheel', onWheel, { passive: false });
                figure.addEventListener('pointerdown', onPointerDown);
                figure.addEventListener('dblclick', onDoubleClick);
                const hud = figure.querySelector('.mermaid-hud');
                if (hud) hud.addEventListener('click', onHudClick);
            }

            function cacheRect(figure) {
                const s = states.get(figure);
                if (!s) return;
                const previous = s.rect;
                s.rect = figure.getBoundingClientRect();
                // Zoomed out, the offsets hold the centring for the old box
                // size: move them by the change of that centre, so a centred
                // drawing stays centred and a deliberate pan is kept.
                if (previous && s.scale < 1) {
                    const dx = (s.rect.width - previous.width) * (1 - s.scale) / 2;
                    const dy = (s.rect.height - previous.height) * (1 - s.scale) / 2;
                    if (dx || dy) {
                        s.tx += dx;
                        s.ty += dy;
                        apply(figure, s);
                    }
                }
            }

            function apply(figure, s) {
                if (s.raf) return;
                s.raf = requestAnimationFrame(() => {
                    s.raf = 0;
                    s.surface.style.transform = 'translate(' + s.tx + 'px,' + s.ty + 'px) scale(' + s.scale + ')';
                    const lvl = figure.querySelector('.mermaid-hud-level');
                    const level = Math.round(s.scale * 100) + '%';
                    if (lvl && lvl.textContent !== level) {
                        lvl.textContent = level;
                    }
                });
            }

            function zoomAt(figure, x, y, k) {
                const s = states.get(figure);
                if (!s) return;
                const next = Math.max(s.min, Math.min(s.max, s.scale * k));
                if (next === s.scale) return;
                const ratio = next / s.scale;
                s.tx = x - (x - s.tx) * ratio;
                s.ty = y - (y - s.ty) * ratio;
                s.scale = next;
                if (s.scale <= 1.001) {
                    // At or below 100% the whole drawing fits: keep it centred
                    // in its box (the transform origin is the top-left corner).
                    if (!s.rect) cacheRect(figure);
                    s.tx = s.rect.width * (1 - s.scale) / 2;
                    s.ty = s.rect.height * (1 - s.scale) / 2;
                }
                apply(figure, s);
            }

            function reset(figure) {
                const s = states.get(figure);
                if (!s) return;
                s.tx = 0; s.ty = 0; s.scale = 1;
                apply(figure, s);
            }

            function step(figure, factor) {
                const s = states.get(figure);
                if (!s) return;
                if (!s.rect) cacheRect(figure);
                const r = s.rect;
                zoomAt(figure, r.width / 2, r.height / 2, factor);
            }

            function onWheel(e) {
                // ⌘/Ctrl + wheel zooms; macOS pinch synthesizes wheel + ctrlKey.
                // Plain wheel falls through to the page scroll (don't preventDefault).
                if (!(e.ctrlKey || e.metaKey)) return;
                const figure = e.currentTarget;
                const s = states.get(figure);
                if (!s) return;
                e.preventDefault();
                if (!s.rect) cacheRect(figure);
                const r = s.rect;
                const k = Math.exp(-e.deltaY * 0.01);
                zoomAt(figure, e.clientX - r.left, e.clientY - r.top, k);
            }

            function onPointerDown(e) {
                if (e.button !== 0) return;
                const figure = e.currentTarget;
                const s = states.get(figure);
                if (!s) return;
                if (e.target.closest('.mermaid-hud')) return;
                figure.setPointerCapture(e.pointerId);
                s.dragging = true;
                s.lastX = e.clientX;
                s.lastY = e.clientY;
                figure.addEventListener('pointermove', onPointerMove);
                figure.addEventListener('pointerup', onPointerUp);
                figure.addEventListener('pointercancel', onPointerUp);
            }

            function onPointerMove(e) {
                const figure = e.currentTarget;
                const s = states.get(figure);
                if (!s || !s.dragging) return;
                s.tx += e.clientX - s.lastX;
                s.ty += e.clientY - s.lastY;
                s.lastX = e.clientX;
                s.lastY = e.clientY;
                apply(figure, s);
            }

            function onPointerUp(e) {
                const figure = e.currentTarget;
                const s = states.get(figure);
                if (!s) return;
                s.dragging = false;
                figure.removeEventListener('pointermove', onPointerMove);
                figure.removeEventListener('pointerup', onPointerUp);
                figure.removeEventListener('pointercancel', onPointerUp);
            }

            function onDoubleClick(e) {
                const figure = e.currentTarget;
                if (e.target.closest('.mermaid-hud')) return;
                const s = states.get(figure);
                if (!s) return;
                if (Math.abs(s.scale - 1) > 0.001) {
                    reset(figure);
                } else {
                    if (!s.rect) cacheRect(figure);
                    const r = s.rect;
                    zoomAt(figure, e.clientX - r.left, e.clientY - r.top, 2);
                }
            }

            function onHudClick(e) {
                const btn = e.target.closest('[data-mm-act]');
                if (!btn) return;
                e.stopPropagation();
                const figure = btn.closest('.mermaid-figure');
                if (!figure) return;
                figure.focus();
                runHudAction(figure, btn.dataset.mmAct);
            }

            function runHudAction(figure, act) {
                switch (act) {
                    case 'in':    step(figure, 1.25); break;
                    case 'out':   step(figure, 0.8);  break;
                    case 'reset': reset(figure);      break;
                    case 'copy':  copySource(figure); break;
                }
            }

            // Copies the text the figure was drawn from, through the host's
            // `copyText`. The HTML button shows a check mark for a moment,
            // as a code block's does.
            async function copySource(figure) {
                const value = figure.querySelector('.mermaid')?.__mdSrc?.replace(/\\s+$/, '');
                if (!value || !(await copyText(value))) return;
                const button = figure.querySelector('.mermaid-hud [data-mm-act="copy"]');
                if (!button) return;
                button.classList.add('is-copied');
                button.setAttribute('aria-label', messages.copied);
                clearTimeout(button.__mdCopyTimer);
                button.__mdCopyTimer = setTimeout(() => {
                    button.classList.remove('is-copied');
                    button.setAttribute('aria-label', messages.copy);
                }, 1100);
            }

            const ro = new ResizeObserver((entries) => {
                for (const entry of entries) cacheRect(entry.target);
            });

            function bootstrap() {
                const figures = document.querySelectorAll('.mermaid-figure');
                if (!figures.length) return;
                const io = new IntersectionObserver((entries) => {
                    const visible = entries.filter((entry) => entry.isIntersecting).map((entry) => entry.target);
                    if (!visible.length) return;
                    for (const figure of visible) {
                        io.unobserve(figure);
                        ro.observe(figure);
                    }
                    renderFigures(visible);
                }, { rootMargin: '300px 0px' });
                figures.forEach((f) => io.observe(f));
            }

            return { bootstrap };
        }
    """

    private static let cachedSafePeleVendorJS: String? = {
        guard let vendorJS = bundledVendorResource("pele.global", ext: "js", subdir: "Vendor/Pele") else {
            return nil
        }
        return vendorJS.replacingOccurrences(of: "</script", with: "<\\/script", options: [.caseInsensitive])
    }()

    static var mermaidScript: VendorEmission {
        mermaidScript(nonce: nil)
    }

    static func mermaidScript(nonce: String?) -> VendorEmission {
        guard let safeVendor = cachedSafePeleVendorJS else {
            return VendorEmission(head: mermaidFallbackScript(nonce: nonce))
        }
        let nonceAttr = nonce.map { " nonce=\"\($0)\"" } ?? ""
        return VendorEmission(
            body: """
            <script\(nonceAttr)>
            \(safeVendor)

            const __mdpMermaid = \(mermaidInitWiring);
            if (window.MdPreview && window.MdPreview.registerReapplier) {
                window.MdPreview.registerReapplier(__mdpMermaid.bootstrap);
            }
            if (document.readyState === 'loading') {
                document.addEventListener('DOMContentLoaded', __mdpMermaid.bootstrap, { once: true });
            } else {
                __mdpMermaid.bootstrap();
            }
            </script>
            """
        )
    }
}
