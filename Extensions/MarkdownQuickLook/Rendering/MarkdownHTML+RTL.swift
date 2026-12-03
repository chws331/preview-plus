//
//  MarkdownHTML+RTL.swift
//  md-preview
//
//  Right-to-left direction detection and dir attribute injection.
//

import Foundation

// `nonisolated` matters: the targets default to MainActor isolation, and
// rendering runs off the main actor.
nonisolated extension MarkdownHTML {
    // MARK: - RTL Direction

    // Matches opening block-level tags whose direction controls alignment and
    // logical-edge styling such as blockquote borders.
    private static let rtlTagRegex: NSRegularExpression = {
        // swiftlint:disable:next force_try
        try! NSRegularExpression(
            pattern: #"<(blockquote|p|li|h[1-6])(\s[^>]*)?>"#,
            options: [.caseInsensitive]
        )
    }()

    // RTL Unicode ranges: Hebrew, Arabic (+ supplements), Syriac, Thaana, N'Ko, Samaritan, Mandaic
    private static let rtlRanges: [ClosedRange<UInt32>] = [
        0x0590...0x05FF, 0x0600...0x06FF, 0x0700...0x074F, 0x0750...0x077F,
        0x0780...0x07BF, 0x07C0...0x07FF, 0x0800...0x083F, 0x0840...0x085F,
        0x08A0...0x08FF, 0xFB50...0xFDFF, 0xFE70...0xFEFF
    ]

    /// Over-inclusive by design: CommonMark decodes numeric character
    /// references before formatting, so any `&#` might become RTL text.
    /// False positives only take the existing slow path; false negatives
    /// would skip direction inference.
    static func sourceMayNeedRTLDirection(_ source: String) -> Bool {
        var previousWasAmpersand = false
        for scalar in source.unicodeScalars {
            if scalar.value >= 0x0590,
               scalar.value <= 0xFEFF,
               isRTL(scalar) {
                return true
            }
            if previousWasAmpersand, scalar.value == 0x23 {
                return true
            }
            previousWasAmpersand = scalar.value == 0x26
        }
        return false
    }

    static func injectRTLDirection(in html: String) -> String {
        let nsHtml = html as NSString
        let matches = rtlTagRegex.matches(in: html, range: NSRange(location: 0, length: nsHtml.length))
        guard !matches.isEmpty else { return html }

        var result = ""
        result.reserveCapacity(html.count + matches.count * 12)
        var cursor = 0

        for match in matches {
            result += nsHtml.substring(with: NSRange(location: cursor, length: match.range.location - cursor))
            let tag = nsHtml.substring(with: match.range(at: 1))
            let attrs = match.range(at: 2).location != NSNotFound ? nsHtml.substring(with: match.range(at: 2)) : ""

            if attrs.lowercased().contains("dir=") {
                result += nsHtml.substring(with: match.range)
            } else if let matchRange = Range(match.range, in: html),
                      let first = firstStrongScalar(in: html, startingAt: matchRange.upperBound, closingTag: tag),
                      isRTL(first) {
                result += "<\(tag)\(attrs) dir=\"rtl\">"
            } else {
                result += nsHtml.substring(with: match.range)
            }
            cursor = match.range.location + match.range.length
        }
        result += nsHtml.substring(from: cursor)
        return result
    }

    private static func firstStrongScalar(
        in html: String,
        startingAt start: String.Index,
        closingTag: String
    ) -> Unicode.Scalar? {
        let lowerTag = closingTag.lowercased()
        let scalars = html.unicodeScalars
        var index = start
        var nestedSameTagDepth = 0
        var visibleCharactersSeen = 0
        var tagsSkipped = 0

        while index < scalars.endIndex, visibleCharactersSeen < 512, tagsSkipped < 256 {
            let scalar = scalars[index]
            if scalar == "<" {
                guard let tagEnd = scalars[index...].firstIndex(of: ">") else {
                    break
                }
                let inner = String(scalars[scalars.index(after: index)..<tagEnd])
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                    .lowercased()
                if inner.hasPrefix("/") {
                    let closingName = inner.dropFirst().prefix(while: { $0.isLetter || $0.isNumber })
                    if closingName == lowerTag {
                        if nestedSameTagDepth == 0 { break }
                        nestedSameTagDepth -= 1
                    }
                } else {
                    let openingName = inner.prefix(while: { $0.isLetter || $0.isNumber })
                    if openingName == lowerTag, !inner.hasSuffix("/") {
                        nestedSameTagDepth += 1
                    }
                }
                tagsSkipped += 1
                index = scalars.index(after: tagEnd)
                continue
            }

            if scalar == "&",
               let parsed = decodeCharacterReference(in: scalars, startingAt: index) {
                index = parsed.nextIndex
                if let decoded = parsed.scalar {
                    visibleCharactersSeen += 1
                    if isStrongDirectionScalar(decoded) {
                        return decoded
                    }
                }
                continue
            }

            visibleCharactersSeen += 1
            if isStrongDirectionScalar(scalar) {
                return scalar
            }
            index = scalars.index(after: index)
        }
        return nil
    }

    private static let neutralNamedEntities: Set<String> = [
        "quot", "amp", "lt", "gt", "apos", "nbsp", "ensp", "emsp", "thinsp",
        "ndash", "mdash", "lsquo", "rsquo", "sbquo", "ldquo", "rdquo", "bdquo",
        "laquo", "raquo", "lsaquo", "rsaquo", "hellip", "bull", "middot",
        "shy", "zwj", "zwnj"
    ]

    private static func decodeCharacterReference(
        in scalars: String.UnicodeScalarView,
        startingAt ampersandIndex: String.Index
    ) -> (scalar: Unicode.Scalar?, nextIndex: String.Index)? {
        let afterAmp = scalars.index(after: ampersandIndex)
        var cursor = afterAmp
        var count = 0
        while cursor < scalars.endIndex, count < 16 {
            let s = scalars[cursor]
            if s == ";" {
                let body = String(scalars[afterAmp..<cursor])
                let nextIndex = scalars.index(after: cursor)
                if body.hasPrefix("#") {
                    let isHex = body.hasPrefix("#x") || body.hasPrefix("#X")
                    let digits = body.dropFirst(isHex ? 2 : 1)
                    guard !digits.isEmpty,
                          let code = UInt32(digits, radix: isHex ? 16 : 10),
                          let decoded = Unicode.Scalar(code) else {
                        return nil
                    }
                    return (decoded, nextIndex)
                }
                let lower = body.lowercased()
                if lower == "rlm" {
                    return (Unicode.Scalar(0x05D0), nextIndex)
                }
                if lower == "lrm" {
                    return (Unicode.Scalar(0x0041), nextIndex)
                }
                if neutralNamedEntities.contains(lower) {
                    return (nil, nextIndex)
                }
                return nil
            }
            if s == "<" || s == "&" || s.properties.isWhitespace {
                return nil
            }
            cursor = scalars.index(after: cursor)
            count += 1
        }
        return nil
    }

    private static func isStrongDirectionScalar(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar.properties.generalCategory {
        case .uppercaseLetter, .lowercaseLetter, .titlecaseLetter,
             .modifierLetter, .otherLetter, .nonspacingMark, .spacingMark, .enclosingMark:
            return true
        default:
            return false
        }
    }

    private static func isRTL(_ scalar: Unicode.Scalar) -> Bool {
        rtlRanges.contains { $0.contains(scalar.value) }
    }
}
