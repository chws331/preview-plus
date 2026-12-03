//
//  LineNumberRulerView.swift
//  CodeQuickLook
//

import AppKit

@MainActor
final class LineNumberRulerView: NSRulerView {
    private weak var textView: NSTextView?
    private var lineStartOffsets: [Int] = [0]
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

    func updateLineIndex(for text: String) {
        var offsets: [Int] = [0]
        let utf16 = text.utf16
        offsets.reserveCapacity(max(64, utf16.count / 40))

        var index = utf16.startIndex
        var offset = 0
        while index < utf16.endIndex {
            let unit = utf16[index]
            if unit == 0x0D { // \r or \r\n
                let next = utf16.index(after: index)
                if next < utf16.endIndex, utf16[next] == 0x0A {
                    offset += 2
                    index = utf16.index(after: next)
                } else {
                    offset += 1
                    index = next
                }
                offsets.append(offset)
                continue
            } else if unit == 0x0A || unit == 0x0085 || unit == 0x2028 || unit == 0x2029 {
                offset += 1
                index = utf16.index(after: index)
                offsets.append(offset)
                continue
            }
            offset += 1
            index = utf16.index(after: index)
        }
        lineStartOffsets = offsets
    }

    private func lineNumber(forUTF16Offset offset: Int) -> Int {
        var low = 0
        var high = lineStartOffsets.count
        while low < high {
            let mid = low + (high - low) / 2
            if lineStartOffsets[mid] <= offset {
                low = mid + 1
            } else {
                high = mid
            }
        }
        return max(1, low)
    }

    func updateThickness(forLineCount lineCount: Int) {
        let digits = max(2, String(lineCount).count)
        let sample = String(repeating: "9", count: digits) as NSString
        let digitWidth = sample.size(withAttributes: [.font: lineNumberFont]).width
        let needed = ceil(digitWidth + 18.0)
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

        guard let nsString = textView.textStorage?.mutableString else { return }
        let charRange = layoutManager.characterRange(forGlyphRange: glyphRange, actualGlyphRange: nil)

        let startIndex = nsString.lineRange(for: NSRange(location: charRange.location, length: 0)).location
        var lineNumber = lineNumber(forUTF16Offset: startIndex)

        let attrs: [NSAttributedString.Key: Any] = [
            .font: lineNumberFont,
            .foregroundColor: lineNumberColor,
        ]

        var index = startIndex
        let maxIndex = NSMaxRange(charRange)
        let glyphCount = layoutManager.numberOfGlyphs
        while index <= maxIndex && index < nsString.length {
            let lineRange = nsString.lineRange(for: NSRange(location: index, length: 0))
            let glyphIndex = layoutManager.glyphIndexForCharacter(at: lineRange.location)
            if glyphIndex < glyphCount {
                var effectiveRange = NSRange()
                let lineRect = layoutManager.lineFragmentRect(
                    forGlyphAt: glyphIndex,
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
