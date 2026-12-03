//
//  ArchiveFolderEngineTests.swift
//  PreviewPlusTests
//

import AppKit
import Foundation
import PreviewCore
import Testing

@Suite("Archive & Folder Engine")
struct ArchiveFolderEngineTests {
    @Test("ArchiveTreeBuilder builds virtual folder hierarchy and sorts folders first")
    func archiveTreeBuildAndSort() {
        let entries = [
            ArchiveRawEntry(path: "docs/guide.md", isDirectory: false, uncompressedSize: 420),
            ArchiveRawEntry(path: "src/main.swift", isDirectory: false, uncompressedSize: 1200),
            ArchiveRawEntry(path: ".DS_Store", isDirectory: false, uncompressedSize: 6148),
            ArchiveRawEntry(path: "README.txt", isDirectory: false, uncompressedSize: 80),
        ]

        let visibleOnly = ArchiveTreeBuilder.build(
            from: entries,
            showsHiddenFiles: false,
            sortField: .name,
            sortAscending: true
        )
        #expect(visibleOnly.summary.folderCount == 2)
        #expect(visibleOnly.summary.fileCount == 3)
        #expect(visibleOnly.roots.map(\.name) == ["docs", "src", "README.txt"])
        #expect(visibleOnly.roots[0].byteSize == 420)

        let withHidden = ArchiveTreeBuilder.build(
            from: entries,
            showsHiddenFiles: true,
            sortField: .name,
            sortAscending: true
        )
        #expect(withHidden.summary.fileCount == 4)
    }

    @Test("DirectoryScanner lists files, skips hidden by default, and computes recursive size")
    func directoryScannerListingAndSizing() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("PreviewPlusDirTest-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let subDir = tempDir.appendingPathComponent("Sub")
        try FileManager.default.createDirectory(at: subDir, withIntermediateDirectories: true)
        try Data("hello".utf8).write(to: tempDir.appendingPathComponent("a.txt"))
        try Data("secret".utf8).write(to: tempDir.appendingPathComponent(".hidden"))
        try Data("nested1234".utf8).write(to: subDir.appendingPathComponent("b.txt"))

        let visible = try DirectoryScanner.listChildren(
            of: tempDir,
            showsHiddenFiles: false,
            sortField: .name,
            sortAscending: true,
            includeImageDimensions: false
        )
        #expect(visible.map(\.name) == ["Sub", "a.txt"])

        let all = try DirectoryScanner.listChildren(
            of: tempDir,
            showsHiddenFiles: true,
            sortField: .name,
            sortAscending: true,
            includeImageDimensions: false
        )
        #expect(all.contains(where: { $0.name == ".hidden" }))

        let subSize = DirectoryScanner.calculateRecursiveByteSize(of: subDir)
        #expect(subSize == 10)
    }

    @Test("ArchiveScanner inspects a real ZIP archive via libarchive")
    func archiveScannerReadsRealZip() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("PreviewPlusZipTest-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let srcDir = tempDir.appendingPathComponent("payload")
        try FileManager.default.createDirectory(at: srcDir, withIntermediateDirectories: true)
        try Data("Sample content".utf8).write(to: srcDir.appendingPathComponent("hello.txt"))

        let zipURL = tempDir.appendingPathComponent("test.zip")
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/bin/zip")
        proc.arguments = ["-rq", zipURL.path, "payload"]
        proc.currentDirectoryURL = tempDir
        try proc.run()
        proc.waitUntilExit()
        #expect(proc.terminationStatus == 0)

        let scan = try ArchiveScanner.scan(url: zipURL, format: .zip)
        #expect(scan.rawEntries.contains(where: { $0.path.contains("hello.txt") }))

        // Verify ZIP-based package extension (.jar) also inspects via libarchive
        let jarURL = tempDir.appendingPathComponent("library.jar")
        try FileManager.default.copyItem(at: zipURL, to: jarURL)
        let jarScan = try ArchiveScanner.scan(url: jarURL, format: .jar)
        #expect(jarScan.rawEntries.contains(where: { $0.path.contains("hello.txt") }))

        // Verify single-file compression filename inference
        #expect(PreviewTargetClassifier.inferredInnerFilename(for: "backup.sql.lzma", format: .lzma) == "backup.sql")
        #expect(PreviewTargetClassifier.inferredInnerFilename(for: "dump.tar.lz", format: .lzip) == "dump.tar")
        #expect(PreviewTargetClassifier.inferredInnerFilename(for: "notes.txt.Z", format: .compress) == "notes.txt")
    }

    @Test("ArchiveTreeBuilder merges encrypted directory flags safely")
    func encryptedDirectoryPropagation() {
        let entries = [
            ArchiveRawEntry(path: "secret/", isDirectory: true, uncompressedSize: nil, isEncrypted: false),
            ArchiveRawEntry(path: "secret/", isDirectory: true, uncompressedSize: nil, isEncrypted: true),
            ArchiveRawEntry(path: "secret/key.txt", isDirectory: false, uncompressedSize: 32, isEncrypted: true),
        ]
        let built = ArchiveTreeBuilder.build(
            from: entries,
            showsHiddenFiles: false,
            sortField: .name,
            sortAscending: true
        )
        #expect(built.roots.first?.isEncrypted == true)
    }

    @Test("ArchiveScanner rejects uncompressed corrupt data for raw stream formats")
    func rawStreamRequiresCompressionFilter() throws {
        let tempFile = FileManager.default.temporaryDirectory.appendingPathComponent("corrupt-\(UUID().uuidString).gz")
        try Data("not actually gzipped".utf8).write(to: tempFile)
        defer { try? FileManager.default.removeItem(at: tempFile) }

        #expect(throws: Error.self) {
            _ = try ArchiveScanner.scan(url: tempFile, format: .gzip)
        }
    }

    @Test("ArchiveScanner scans tar.gz, tar.bz2, tar.xz and blocks directory-name skip-budget bypass")
    func compressedTarFormatsAndBombSkipCap() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("PreviewPlusTarTest-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let srcDir = tempDir.appendingPathComponent("src")
        try FileManager.default.createDirectory(at: srcDir, withIntermediateDirectories: true)
        try Data("hello tar".utf8).write(to: srcDir.appendingPathComponent("item.txt"))

        for (ext, flag, format) in [
            ("tar.gz", "-czf", PreviewArchiveFormat.tarGzip),
            ("tar.bz2", "-cjf", PreviewArchiveFormat.tarBzip2),
            ("tar.xz", "-cJf", PreviewArchiveFormat.tarXZ),
        ] {
            let archiveURL = tempDir.appendingPathComponent("sample.\(ext)")
            let tarProc = Process()
            tarProc.executableURL = URL(fileURLWithPath: "/usr/bin/tar")
            tarProc.arguments = [flag, archiveURL.path, "-C", tempDir.path, "src"]
            try tarProc.run()
            tarProc.waitUntilExit()
            #expect(tarProc.terminationStatus == 0)

            let scanned = try ArchiveScanner.scan(url: archiveURL, format: format)
            #expect(scanned.rawEntries.contains(where: { $0.path.contains("item.txt") }))
        }

        // Build a valid tar stream whose first entry has a trailing "/" (DIRTYPE) with an 8192-byte payload > skip budget.
        func makeTarEntry(name: String, typeFlag: UInt8, payload: Data) -> Data {
            var header = Data(count: 512)
            func writeASCII(_ str: String, at offset: Int, maxLen: Int) {
                let bytes = Array(str.utf8.prefix(maxLen))
                header.replaceSubrange(offset..<(offset + bytes.count), with: bytes)
            }
            writeASCII(name, at: 0, maxLen: 100)
            writeASCII("0000755\0", at: 100, maxLen: 8)
            writeASCII("0000000\0", at: 108, maxLen: 8)
            writeASCII("0000000\0", at: 116, maxLen: 8)
            writeASCII(String(format: "%011o\0", payload.count), at: 124, maxLen: 12)
            writeASCII("00000000000\0", at: 136, maxLen: 12)
            writeASCII("        ", at: 148, maxLen: 8)
            header[156] = typeFlag
            writeASCII("ustar\0", at: 257, maxLen: 6)
            writeASCII("00", at: 263, maxLen: 2)

            let checksum = header.reduce(0) { $0 + Int($1) }
            writeASCII(String(format: "%06o\0 ", checksum), at: 148, maxLen: 8)

            var out = header
            out.append(payload)
            let rem = payload.count % 512
            if rem != 0 {
                out.append(Data(count: 512 - rem))
            }
            return out
        }

        var rawTar = makeTarEntry(name: "bomb/", typeFlag: UInt8(ascii: "5"), payload: Data(repeating: 0x41, count: 8_192))
        rawTar.append(makeTarEntry(name: "after.txt", typeFlag: UInt8(ascii: "0"), payload: Data("ok".utf8)))
        rawTar.append(Data(count: 1024))

        let rawTarURL = tempDir.appendingPathComponent("bomb.tar")
        try rawTar.write(to: rawTarURL)
        let gzProc = Process()
        gzProc.executableURL = URL(fileURLWithPath: "/usr/bin/gzip")
        gzProc.arguments = ["-f", rawTarURL.path]
        try gzProc.run()
        gzProc.waitUntilExit()
        #expect(gzProc.terminationStatus == 0)

        let bombTarGz = tempDir.appendingPathComponent("bomb.tar.gz")
        let cappedScan = try ArchiveScanner.scan(
            url: bombTarGz,
            format: .tarGzip,
            maxContainerSkipBytes: 1024
        )
        #expect(cappedScan.isTruncated)
        #expect(!cappedScan.rawEntries.contains(where: { $0.path == "after.txt" }))
    }

    @Test("ArchiveTreeBuilder handles deep nesting iteratively and DirectoryScanner avoids symlink loops")
    func deepNestingAndSymlinkLoops() throws {
        let deepPath = (0..<500).map { "d\($0)" }.joined(separator: "/") + "/leaf.txt"
        let built = ArchiveTreeBuilder.build(
            from: [ArchiveRawEntry(path: deepPath, isDirectory: false, uncompressedSize: 12)],
            showsHiddenFiles: false,
            sortField: .name,
            sortAscending: true
        )
        #expect(built.summary.isTruncated)
        #expect(built.summary.fileCount == 1)
        let resorted = ArchiveTreeBuilder.resortTree(built.roots, by: .size, ascending: false)
        #expect(resorted.count == 1)

        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("PreviewPlusLoopTest-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        try Data("12345".utf8).write(to: tempDir.appendingPathComponent("file.txt"))
        let loopLink = tempDir.appendingPathComponent("self_loop")
        try FileManager.default.createSymbolicLink(at: loopLink, withDestinationURL: tempDir)

        let size = DirectoryScanner.calculateRecursiveByteSize(of: tempDir)
        #expect(size == 5)
    }

    @Test("BackgroundWork propagates cancellation and PreviewThumbnailLoader isolates keys")
    @MainActor
    func backgroundWorkAndThumbnailLoader() async throws {
        let task = Task {
            try await BackgroundWork.run(priority: .userInitiated) {
                for _ in 0..<200 {
                    try BackgroundWork.checkCancellation()
                    Thread.sleep(forTimeInterval: 0.01)
                }
                return 1
            }
        }
        try await Task.sleep(for: .milliseconds(40))
        task.cancel()
        do {
            _ = try await task.value
            Issue.record("Expected BackgroundWork.run to throw CancellationError")
        } catch is CancellationError {}

        let loader = PreviewThumbnailLoader()
        let node = PreviewNode(
            name: "sample.png",
            relativePath: "sample.png",
            fileURL: URL(fileURLWithPath: "/tmp/nonexistent-\(UUID().uuidString).png"),
            isDirectory: false
        )
        loader.requestThumbnailIfNeeded(for: node, scale: 2.0, pointSize: 18) { _ in }
        loader.cancelAll()
        loader.requestThumbnailIfNeeded(for: node, scale: 2.0, pointSize: 32) { _ in }
        loader.clearCache()
    }
}
