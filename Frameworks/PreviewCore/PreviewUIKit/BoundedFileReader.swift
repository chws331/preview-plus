//
//  BoundedFileReader.swift
//  PreviewCore
//

import Foundation

public struct BoundedFileReadResult: Equatable, Sendable {
    public let data: Data
    public let totalFileSize: Int64
    public let isTruncated: Bool

    public init(data: Data, totalFileSize: Int64, isTruncated: Bool) {
        self.data = data
        self.totalFileSize = totalFileSize
        self.isTruncated = isTruncated
    }
}

public enum BoundedFileReader {
    public static func readPrefix(of url: URL, maxBytes: Int) throws -> BoundedFileReadResult {
        let limit = max(1, maxBytes)
        let resourceValues = try? url.resourceValues(forKeys: [.fileSizeKey])
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }

        let totalFileSize: Int64
        if let reported = resourceValues?.fileSize {
            totalFileSize = Int64(reported)
        } else {
            let endOffset = try handle.seekToEnd()
            totalFileSize = Int64(endOffset)
            try handle.seek(toOffset: 0)
        }

        var data = try handle.read(upToCount: limit + 1) ?? Data()
        let isTruncated = data.count > limit || totalFileSize > Int64(limit)
        if data.count > limit {
            data.removeLast(data.count - limit)
        }
        return BoundedFileReadResult(
            data: data,
            totalFileSize: max(totalFileSize, Int64(data.count)),
            isTruncated: isTruncated
        )
    }

    public static func decodeUTF8Prefix(from data: Data, isTruncated: Bool) -> String {
        guard !data.isEmpty else { return "" }

        // Check 4-byte UTF-32 BOMs before 2-byte UTF-16 BOMs (FF FE 00 00 starts with FF FE).
        if data.starts(with: [0xFF, 0xFE, 0x00, 0x00]) {
            let payload = trimmedUTF32(data.dropFirst(4), isTruncated: isTruncated)
            if let str = String(data: payload, encoding: .utf32LittleEndian) {
                return str
            }
        }
        if data.starts(with: [0x00, 0x00, 0xFE, 0xFF]) {
            let payload = trimmedUTF32(data.dropFirst(4), isTruncated: isTruncated)
            if let str = String(data: payload, encoding: .utf32BigEndian) {
                return str
            }
        }

        if data.starts(with: [0xEF, 0xBB, 0xBF]) {
            let sliced = trimIncompleteTrailingUTF8(data.dropFirst(3), isTruncated: isTruncated)
            return String(data: sliced, encoding: .utf8) ?? String(decoding: sliced, as: UTF8.self)
        }
        if data.starts(with: [0xFE, 0xFF]) {
            let payload = trimmedUTF16(data.dropFirst(2), bigEndian: true, isTruncated: isTruncated)
            if let str = String(data: payload, encoding: .utf16BigEndian) {
                return str
            }
        }
        if data.starts(with: [0xFF, 0xFE]) {
            let payload = trimmedUTF16(data.dropFirst(2), bigEndian: false, isTruncated: isTruncated)
            if let str = String(data: payload, encoding: .utf16LittleEndian) {
                return str
            }
        }

        let cleanUTF8 = trimIncompleteTrailingUTF8(data, isTruncated: isTruncated)
        if let utf8 = String(data: cleanUTF8, encoding: .utf8) {
            return utf8
        }
        return String(decoding: cleanUTF8, as: UTF8.self)
    }

    public static func looksLikeMPEGTransportStream(_ data: Data) -> Bool {
        let sample = data.prefix(4_096)
        guard !sample.isEmpty else { return false }

        let bytes = Array(sample)
        let layouts: [(packetSize: Int, syncOffset: Int)] = [
            (188, 0),
            (192, 4),
            (204, 0),
        ]

        for layout in layouts {
            let minPackets = 3
            guard bytes.count >= layout.syncOffset + layout.packetSize * (minPackets - 1) + 1 else {
                continue
            }
            var packetIndex = 0
            var matched = true
            while layout.syncOffset + packetIndex * layout.packetSize < bytes.count && packetIndex < 5 {
                if bytes[layout.syncOffset + packetIndex * layout.packetSize] != 0x47 {
                    matched = false
                    break
                }
                packetIndex += 1
            }
            if matched && packetIndex >= minPackets {
                return true
            }
        }

        return false
    }

    public static func looksBinary(_ data: Data) -> Bool {
        guard !data.isEmpty else { return false }
        if data.starts(with: [0xFE, 0xFF])
            || data.starts(with: [0xFF, 0xFE])
            || data.starts(with: [0x00, 0x00, 0xFE, 0xFF]) {
            return false
        }
        let sample = data.prefix(8_192)
        var suspiciousControlCount = 0
        for byte in sample {
            if byte == 0 {
                return true
            }
            // Allow \t (0x09), \n (0x0A), \v (0x0B), \f (0x0C), \r (0x0D), and ESC (0x1B) for ANSI logs.
            if byte < 0x09 || (byte >= 0x0E && byte < 0x20 && byte != 0x1B) || byte == 0x7F {
                suspiciousControlCount += 1
            }
        }
        return suspiciousControlCount >= 4 && suspiciousControlCount * 100 > sample.count
    }

    private static func trimIncompleteTrailingUTF8(_ data: Data, isTruncated: Bool) -> Data {
        guard isTruncated, !data.isEmpty else { return data }

        // Walk back at most 4 bytes if the cut landed inside a multi-byte UTF-8 sequence.
        var cursor = data.endIndex
        var continuationCount = 0
        while cursor > data.startIndex && continuationCount < 4 {
            let prev = data.index(before: cursor)
            let byte = data[prev]
            if (byte & 0xC0) == 0x80 {
                continuationCount += 1
                cursor = prev
            } else if byte >= 0xC0 {
                let expectedLength: Int
                if (byte & 0xE0) == 0xC0 {
                    expectedLength = 2
                } else if (byte & 0xF0) == 0xE0 {
                    expectedLength = 3
                } else if (byte & 0xF8) == 0xF0 {
                    expectedLength = 4
                } else {
                    expectedLength = 1
                }
                let actualLength = continuationCount + 1
                if actualLength < expectedLength {
                    return data[..<prev]
                }
                return data
            } else {
                return data
            }
        }
        return data
    }

    private static func trimmedUTF16(_ data: Data, bigEndian: Bool, isTruncated: Bool) -> Data {
        guard isTruncated else { return data }
        var trimmed = data.count % 2 != 0 ? data.dropLast() : data
        if trimmed.count >= 4 {
            let lastTwoStart = trimmed.index(trimmed.endIndex, offsetBy: -2)
            let b0 = trimmed[lastTwoStart]
            let b1 = trimmed[trimmed.index(after: lastTwoStart)]
            let codeUnit = bigEndian ? (UInt16(b0) << 8 | UInt16(b1)) : (UInt16(b1) << 8 | UInt16(b0))
            if (0xD800...0xDBFF).contains(codeUnit) {
                trimmed = trimmed.dropLast(2)
            }
        }
        return trimmed
    }

    private static func trimmedUTF32(_ data: Data, isTruncated: Bool) -> Data {
        guard isTruncated else { return data }
        let rem = data.count % 4
        return rem == 0 ? data : data.dropLast(rem)
    }
}
