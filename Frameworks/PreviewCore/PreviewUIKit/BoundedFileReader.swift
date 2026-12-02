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

        let data = try handle.read(upToCount: limit + 1) ?? Data()
        let isTruncated = data.count > limit || totalFileSize > Int64(limit)
        let prefixData = data.count > limit ? data.prefix(limit) : data
        return BoundedFileReadResult(
            data: Data(prefixData),
            totalFileSize: max(totalFileSize, Int64(prefixData.count)),
            isTruncated: isTruncated
        )
    }

    public static func decodeUTF8Prefix(from data: Data, isTruncated: Bool) -> String {
        guard !data.isEmpty else { return "" }

        if data.starts(with: [0xEF, 0xBB, 0xBF]) {
            let sliced = trimIncompleteTrailingUTF8(Data(data.dropFirst(3)), isTruncated: isTruncated)
            if let str = String(data: sliced, encoding: .utf8) {
                return str
            }
        }
        if data.starts(with: [0xFE, 0xFF]),
           let str = String(data: trimmedUTF16(data, bigEndian: true, isTruncated: isTruncated), encoding: .utf16BigEndian) {
            return str
        }
        if data.starts(with: [0xFF, 0xFE]),
           let str = String(data: trimmedUTF16(data, bigEndian: false, isTruncated: isTruncated), encoding: .utf16LittleEndian) {
            return str
        }

        let cleanUTF8 = trimIncompleteTrailingUTF8(data, isTruncated: isTruncated)
        if let utf8 = String(data: cleanUTF8, encoding: .utf8) {
            return utf8
        }
        if let latin1 = String(data: data, encoding: .isoLatin1) {
            return latin1
        }
        return String(decoding: data, as: UTF8.self)
    }

    public static func looksBinary(_ data: Data) -> Bool {
        guard !data.isEmpty else { return false }
        if data.starts(with: [0xFE, 0xFF]) || data.starts(with: [0xFF, 0xFE]) {
            return false
        }
        let sample = data.prefix(8_192)
        return sample.contains(0)
    }

    private static func trimIncompleteTrailingUTF8(_ data: Data, isTruncated: Bool) -> Data {
        guard isTruncated, !data.isEmpty else { return data }

        // Walk back at most 4 bytes if the cut landed inside a multi-byte UTF-8 sequence.
        var end = data.count
        var continuationCount = 0
        while end > 0 && continuationCount < 4 {
            let byte = data[data.index(data.startIndex, offsetBy: end - 1)]
            if (byte & 0xC0) == 0x80 {
                continuationCount += 1
                end -= 1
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
                    return Data(data.prefix(end - 1))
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
        var trimmed = data.count % 2 != 0 ? Data(data.dropLast()) : data
        if trimmed.count >= 4 {
            let lastTwoStart = trimmed.index(trimmed.endIndex, offsetBy: -2)
            let b0 = trimmed[lastTwoStart]
            let b1 = trimmed[trimmed.index(after: lastTwoStart)]
            let codeUnit = bigEndian ? (UInt16(b0) << 8 | UInt16(b1)) : (UInt16(b1) << 8 | UInt16(b0))
            if (0xD800...0xDBFF).contains(codeUnit) {
                trimmed = Data(trimmed.dropLast(2))
            }
        }
        return trimmed
    }
}
