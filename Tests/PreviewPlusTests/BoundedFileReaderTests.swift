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

    @Test("Detects binary NUL bytes")
    func binaryDetection() {
        #expect(BoundedFileReader.looksBinary(Data([0x41, 0x42, 0x00, 0x43])))
        #expect(!BoundedFileReader.looksBinary(Data("plain text\nline 2".utf8)))
        // UTF-16 LE BOM is text, not binary
        #expect(!BoundedFileReader.looksBinary(Data([0xFF, 0xFE, 0x41, 0x00])))
    }
}
