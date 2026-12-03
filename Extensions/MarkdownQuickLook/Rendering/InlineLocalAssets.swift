import Foundation
import ImageIO
import PreviewCore
import UniformTypeIdentifiers

enum InlineLocalAssets {
    typealias FileReader = (URL) throws -> Data

    /// Reads at most `perImageByteCap` bytes from a regular local file, avoiding
    /// unbounded memory allocations on huge files or special device/FIFO paths.
    static func boundedFileReader(perImageByteCap: Int = 4 * 1024 * 1024) -> FileReader {
        { url in
            let values = try url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey])
            guard values.isRegularFile == true else {
                throw CocoaError(.fileReadNoSuchFile)
            }
            if let fileSize = values.fileSize, fileSize > perImageByteCap {
                throw CocoaError(.fileReadTooLarge)
            }
            let result = try BoundedFileReader.readPrefix(of: url, maxBytes: perImageByteCap)
            guard !result.isTruncated else {
                throw CocoaError(.fileReadTooLarge)
            }
            return result.data
        }
    }

    static func inliningRelativeImages(
        in html: String,
        baseDirectory: URL,
        reader: FileReader = boundedFileReader(),
        perImageByteCap: Int = 4 * 1024 * 1024,
        cumulativeByteCap: Int = 8 * 1024 * 1024
    ) -> String {
        let nsHtml = html as NSString
        let matches = imgSrcRegex.matches(
            in: html,
            range: NSRange(location: 0, length: nsHtml.length)
        )
        guard !matches.isEmpty else { return html }

        var dataURLCache: [String: (dataURL: String, byteCount: Int)] = [:]
        var cumulativeBytes = 0
        var output = ""
        output.reserveCapacity(html.count)
        var cursor = 0

        for match in matches {
            output += nsHtml.substring(with: NSRange(
                location: cursor,
                length: match.range.location - cursor
            ))

            let prefix = nsHtml.substring(with: match.range(at: 1))
            let src = nsHtml.substring(with: match.range(at: 3))
            let suffix = nsHtml.substring(with: match.range(at: 4))

            if let cached = dataURLCache[src] {
                if cumulativeBytes + cached.byteCount <= cumulativeByteCap {
                    cumulativeBytes += cached.byteCount
                    output += "\(prefix)\(cached.dataURL)\(suffix)"
                } else {
                    output += nsHtml.substring(with: match.range)
                }
            } else if let resolved = resolveRelative(src: src, baseDirectory: baseDirectory),
                      isImageFile(resolved),
                      let data = try? reader(resolved),
                      data.count <= perImageByteCap,
                      cumulativeBytes + data.count <= cumulativeByteCap,
                      isImageData(data, url: resolved) {
                let pathExtension = resolved.pathExtension.lowercased()
                let mimeType: String
                if UTType(filenameExtension: pathExtension)?.conforms(to: .svg) == true {
                    mimeType = "image/svg+xml"
                } else {
                    mimeType = UTType(filenameExtension: pathExtension)?.preferredMIMEType
                        ?? "application/octet-stream"
                }
                let dataURL = "data:\(mimeType);base64,\(data.base64EncodedString())"
                dataURLCache[src] = (dataURL: dataURL, byteCount: data.count)
                cumulativeBytes += data.count
                output += "\(prefix)\(dataURL)\(suffix)"
            } else {
                output += nsHtml.substring(with: match.range)
            }

            cursor = match.range.location + match.range.length
        }
        output += nsHtml.substring(from: cursor)
        return output
    }

    // Matches the double-quoted image tags emitted by MarkdownHTML's renderer
    // and the single-quoted ones authors write in raw HTML. Other attributes'
    // quoted values are skipped whole, so `src` text inside them never
    // matches, and the whitespace before `src` skips `data-src`. Group 2 is
    // the quote, group 3 the value, group 4 the closing quote.
    private static let imgSrcRegex: NSRegularExpression = {
        // swiftlint:disable:next force_try
        try! NSRegularExpression(
            pattern: #"(<img\b(?:[^>"']|"[^"]*"|'[^']*')*?\ssrc\s*=\s*(["']))([\s\S]*?)(\2)"#,
            options: [.caseInsensitive]
        )
    }()

    /// Returns nil for srcs that should not be rewritten (URLs with a
    /// scheme, fragment refs, protocol-relative `//host` refs, empty values,
    /// absolute filesystem paths, or paths escaping `baseDirectory`).
    private static func resolveRelative(src attribute: String, baseDirectory: URL) -> URL? {
        let rawSrc = decodingCharacterReferences(attribute)
        let src = stripQueryAndFragment(rawSrc)
        guard !src.isEmpty else { return nil }
        if src.hasPrefix("/") || src.hasPrefix("//") { return nil }
        if hasURLScheme(src) { return nil }

        let decoded = src.removingPercentEncoding ?? src
        guard !decoded.isEmpty else { return nil }
        if decoded.hasPrefix("/") || decoded.hasPrefix("//") || decoded.contains("\0") { return nil }
        if hasURLScheme(decoded) { return nil }

        let base = baseDirectory.resolvingSymlinksInPath().standardizedFileURL
        let candidate = URL(fileURLWithPath: decoded, relativeTo: base)
            .resolvingSymlinksInPath()
            .standardizedFileURL
        guard isDescendantOrSame(candidate, of: base), candidate.path != base.path else {
            return nil
        }
        return candidate
    }

    private static func stripQueryAndFragment(_ value: String) -> String {
        guard let cut = value.firstIndex(where: { $0 == "?" || $0 == "#" }) else {
            return value
        }
        return String(value[..<cut])
    }

    /// Decodes the character references an attribute value can carry:
    /// the XML named ones (case-sensitive, as in HTML) and decimal or hex
    /// numeric ones. Anything else, such as a bare `&` in raw HTML, stays
    /// as written.
    private static func decodingCharacterReferences(_ value: String) -> String {
        guard value.contains("&") else { return value }
        let nsValue = value as NSString
        var output = ""
        var cursor = 0
        for match in characterReferenceRegex.matches(
            in: value,
            range: NSRange(location: 0, length: nsValue.length)
        ) {
            let body = nsValue.substring(with: match.range(at: 1))
            let decoded: String?
            switch body {
            case "amp", "AMP": decoded = "&"
            case "lt", "LT": decoded = "<"
            case "gt", "GT": decoded = ">"
            case "quot", "QUOT": decoded = "\""
            case "apos": decoded = "'"
            case _ where body.hasPrefix("#"):
                let isHex = body.hasPrefix("#x") || body.hasPrefix("#X")
                let digits = body.dropFirst(isHex ? 2 : 1)
                decoded = UInt32(digits, radix: isHex ? 16 : 10).map(htmlNumericCharacter) ?? "\u{FFFD}"
            default: decoded = nil
            }
            guard let decoded else { continue }
            output += nsValue.substring(with: NSRange(location: cursor, length: match.range.location - cursor))
            output += decoded
            cursor = match.range.location + match.range.length
        }
        output += nsValue.substring(from: cursor)
        return output
    }

    /// HTML reads 0x80–0x9F as Windows-1252 (`&#x80;` is `€`), and NUL,
    /// surrogates, and values past U+10FFFF as U+FFFD.
    private static func htmlNumericCharacter(_ value: UInt32) -> String {
        if (0x80...0x9F).contains(value),
           let character = String(bytes: [UInt8(value)], encoding: .windowsCP1252) {
            return character
        }
        guard value != 0, let scalar = Unicode.Scalar(value) else { return "\u{FFFD}" }
        return String(Character(scalar))
    }

    private static let characterReferenceRegex: NSRegularExpression = {
        // swiftlint:disable:next force_try
        try! NSRegularExpression(pattern: #"&([a-zA-Z]+|#[0-9]+|#[xX][0-9a-fA-F]+);"#)
    }()

    private static func isImageFile(_ url: URL) -> Bool {
        UTType(filenameExtension: url.pathExtension)?.conforms(to: .image) ?? false
    }

    private static func isImageData(_ data: Data, url: URL) -> Bool {
        if UTType(filenameExtension: url.pathExtension)?.conforms(to: .svg) == true {
            return SVGRootCheck.hasSVGRoot(data)
        }
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return false }
        return CGImageSourceGetType(source) != nil && CGImageSourceGetCount(source) > 0
    }

    private static func hasURLScheme(_ value: String) -> Bool {
        guard let colon = value.firstIndex(of: ":") else { return false }
        let scheme = value[..<colon]
        guard let first = scheme.first, first.isLetter else { return false }
        return scheme.allSatisfy { c in
            c.isLetter || c.isNumber || c == "+" || c == "." || c == "-"
        }
    }

    static func isDescendantOrSame(_ candidate: URL, of baseDirectory: URL) -> Bool {
        let candidatePath = candidate.resolvingSymlinksInPath().standardizedFileURL.path
        let basePath = baseDirectory.resolvingSymlinksInPath().standardizedFileURL.path
        let prefix = basePath.hasSuffix("/") ? basePath : basePath + "/"
        return candidatePath == basePath || candidatePath.hasPrefix(prefix)
    }
}

/// Parses only up to the first element: an SVG file must have `<svg>` as its
/// root, wherever it sits after the prolog and comments.
private final class SVGRootCheck: NSObject, XMLParserDelegate {
    private var rootName: String?

    static func hasSVGRoot(_ data: Data) -> Bool {
        let check = SVGRootCheck()
        let parser = XMLParser(data: data)
        parser.shouldResolveExternalEntities = false
        parser.delegate = check
        parser.parse()
        guard let name = check.rootName else { return false }
        return name == "svg" || name.hasSuffix(":svg")
    }

    func parser(_ parser: XMLParser, didStartElement elementName: String,
                namespaceURI: String?, qualifiedName: String?,
                attributes: [String: String] = [:]) {
        rootName = elementName
        parser.abortParsing()
    }
}
