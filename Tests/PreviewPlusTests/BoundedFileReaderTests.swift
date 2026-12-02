//
//  BoundedFileReaderTests.swift
//  PreviewPlusTests
//

import Foundation
import PreviewCore
import Testing

@Suite("Bounded File Reader")
struct BoundedFileReaderTests {
    @Test("Reads small file completely without truncation")
    func readsSmallFile() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("small-\(UUID().uuidString).txt")
        let content = "Hello Preview Plus!"
        try Data(content.utf8).write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }

        let result = try BoundedFileReader.readPrefix(of: url, maxBytes: 1024)
        #expect(!result.isTruncated)
        #expect(result.totalFileSize == Int64(content.utf8.count))
        #expect(BoundedFileReader.decodeUTF8Prefix(from: result.data, isTruncated: result.isTruncated) == content)
    }

    @Test("Truncates large file and preserves valid multibyte UTF-8 boundary")
    func truncatesMultibyteUTF8Safely() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("utf8-\(UUID().uuidString).txt")
        let korean = String(repeating: "가나다라마바사", count: 20)
        try Data(korean.utf8).write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }

        // 10 bytes cuts right through the 4th 3-byte UTF-8 character ('라')
        let result = try BoundedFileReader.readPrefix(of: url, maxBytes: 10)
        #expect(result.isTruncated)
        let decoded = BoundedFileReader.decodeUTF8Prefix(from: result.data, isTruncated: result.isTruncated)
        #expect(decoded == "가나다")
    }

    @Test("Detects binary NUL bytes, control characters, and ANSI text")
    func binaryDetection() {
        #expect(BoundedFileReader.looksBinary(Data([0x41, 0x42, 0x00, 0x43])))
        #expect(!BoundedFileReader.looksBinary(Data("plain text\nline 2".utf8)))
        // UTF-16 LE BOM is text, not binary
        #expect(!BoundedFileReader.looksBinary(Data([0xFF, 0xFE, 0x41, 0x00])))
        // ANSI color escape sequences in .log files remain text
        #expect(!BoundedFileReader.looksBinary(Data("\u{1B}[31mERROR\u{1B}[0m\n\u{1B}[33mWARN\u{1B}[0m\n".utf8)))
        // Dense non-whitespace control bytes indicate binary data
        var binaryControl = Data(repeating: 0x41, count: 100)
        binaryControl.append(contentsOf: [0x01, 0x02, 0x03, 0x04, 0x05])
        #expect(BoundedFileReader.looksBinary(binaryControl))
    }

    @Test("Detects MPEG-2 Transport Stream packets without misclassifying TypeScript")
    func mpegTransportStreamDetection() {
        // 188-byte MPEG-TS packets with 0x47 sync byte
        var ts188 = Data(repeating: 0x11, count: 188 * 4)
        for i in 0..<4 { ts188[i * 188] = 0x47 }
        #expect(BoundedFileReader.looksLikeMPEGTransportStream(ts188))

        // 192-byte M2TS packets with 4-byte timestamp prefix + 0x47 sync byte
        var m2ts192 = Data(repeating: 0x22, count: 192 * 4)
        for i in 0..<4 { m2ts192[4 + i * 192] = 0x47 }
        #expect(BoundedFileReader.looksLikeMPEGTransportStream(m2ts192))

        // 204-byte MPEG-TS with FEC
        var ts204 = Data(repeating: 0x33, count: 204 * 3)
        for i in 0..<3 { ts204[i * 204] = 0x47 }
        #expect(BoundedFileReader.looksLikeMPEGTransportStream(ts204))

        // TypeScript file starting with 'G' (0x47) must not be flagged as MPEG-TS
        let tsCode = Data(("""
        G.registerPlugin("demo", () => {
            return { version: 1, name: "preview-plus" };
        });
        """ + String(repeating: "\nexport const x = 1;", count: 40)).utf8)
        #expect(!BoundedFileReader.looksLikeMPEGTransportStream(tsCode))
    }

    @Test("Decodes UTF-16 BOM prefixes cleanly without retaining BOM or misdecoding invalid UTF-8 as Latin1")
    func utf16AndInvalidUTF8Fallback() {
        let utf16LE = Data([0xFF, 0xFE]) + "Hi".data(using: .utf16LittleEndian)!
        #expect(BoundedFileReader.decodeUTF8Prefix(from: utf16LE, isTruncated: false) == "Hi")

        let utf16BE = Data([0xFE, 0xFF]) + "Hi".data(using: .utf16BigEndian)!
        #expect(BoundedFileReader.decodeUTF8Prefix(from: utf16BE, isTruncated: false) == "Hi")

        let utf32LE = Data([0xFF, 0xFE, 0x00, 0x00, 0x41, 0x00, 0x00, 0x00])
        #expect(!BoundedFileReader.looksBinary(utf32LE))

        let invalid = Data([0xFF, 0x80, 0x41])
        let decoded = BoundedFileReader.decodeUTF8Prefix(from: invalid, isTruncated: false)
        #expect(decoded.contains("\u{FFFD}"))
        #expect(decoded.hasSuffix("A"))
    }
}
