//
//  LineNumberRulerView.swift
//  CodeQuickLook
//

import AppKit

@MainActor
final class LineNumberRulerView: NSRulerView {
    private weak var textView: NSTextView?
    var gutterBackgroundColor: NSColor = .textBackgroundColor {
        didSet { needsDisplay = true }
    }
    var lineNumberColor: NSColor = .secondaryLabelColor {
        didSet { needsDisplay = true }
    }
    var separatorColor: NSColor = .separatorColor {
        didSet { needsDisplay = true }
    }
    var lineNumberFont: NSFont = .monospacedDigitSystemFont(ofSize: 11, weight: .regular) {
        didSet { needsDisplay = true }
    }

    init(scrollView: NSScrollView, textView: NSTextView) {
        self.textView = textView
        super.init(scrollView: scrollView, orientation: .verticalRuler)
        self.clientView = textView
        self.ruleThickness = 46
        self.clipsToBounds = true
    }

    @available(*, unavailable)
    required init(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func updateThickness(forLineCount lineCount: Int) {
        let digits = max(2, String(lineCount).count)
        let needed = ceil(CGFloat(digits) * 8.0 + 18.0)
        if abs(ruleThickness - needed) > 1 {
            ruleThickness = needed
        }
        needsDisplay = true
    }

    override func drawHashMarksAndLabels(in rect: NSRect) {
        let clippedRect = bounds.intersection(rect)
        guard !clippedRect.isEmpty else { return }

        gutterBackgroundColor.setFill()
        clippedRect.fill()

        separatorColor.setFill()
        NSRect(x: bounds.maxX - 1, y: clippedRect.minY, width: 1, height: clippedRect.height).fill()

        guard let textView,
              let layoutManager = textView.layoutManager,
              let textContainer = textView.textContainer,
              let scrollView else { return }

        let visibleRect = scrollView.documentVisibleRect
        let textInset = textView.textContainerInset
        let containerVisibleRect = NSRect(
            x: max(0, visibleRect.minX - textInset.width),
            y: max(0, visibleRect.minY - textInset.height),
            width: visibleRect.width,
            height: visibleRect.height + textInset.height
        )
        layoutManager.ensureLayout(forBoundingRect: containerVisibleRect, in: textContainer)
        let glyphRange = layoutManager.glyphRange(forBoundingRect: containerVisibleRect, in: textContainer)
        guard glyphRange.length > 0 else { return }

        let nsString = textView.string as NSString
        let charRange = layoutManager.characterRange(forGlyphRange: glyphRange, actualGlyphRange: nil)

        let startIndex = nsString.lineRange(for: NSRange(location: charRange.location, length: 0)).location
        var lineNumber = 1
        if startIndex > 0 {
            let prefixRange = NSRange(location: 0, length: startIndex)
            nsString.enumerateSubstrings(in: prefixRange, options: [.byLines, .substringNotRequired]) { _, _, _, _ in
                lineNumber += 1
            }
        }

        let attrs: [NSAttributedString.Key: Any] = [
            .font: lineNumberFont,
            .foregroundColor: lineNumberColor,
        ]

        var index = startIndex
        let maxIndex = NSMaxRange(charRange)
        while index <= maxIndex && index < nsString.length {
            let lineRange = nsString.lineRange(for: NSRange(location: index, length: 0))
            let lineGlyphRange = layoutManager.glyphRange(forCharacterRange: lineRange, actualCharacterRange: nil)
            if lineGlyphRange.length > 0 {
                var effectiveRange = NSRange()
                let lineRect = layoutManager.lineFragmentRect(
                    forGlyphAt: lineGlyphRange.location,
                    effectiveRange: &effectiveRange,
                    withoutAdditionalLayout: false
                )
                let label = "\(lineNumber)" as NSString
                let size = label.size(withAttributes: attrs)
                let y = lineRect.minY + textInset.height - visibleRect.minY + (lineRect.height - size.height) * 0.5
                if y + size.height >= clippedRect.minY && y <= clippedRect.maxY {
                    let x = ruleThickness - size.width - 8
                    label.draw(at: NSPoint(x: x, y: y), withAttributes: attrs)
                }
            }
            lineNumber += 1
            let nextIndex = NSMaxRange(lineRange)
            if nextIndex <= index { break }
            index = nextIndex
        }
    }
}
