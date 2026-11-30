//
//  ArchiveFolderEngineTests.swift
//  PreviewPlusTests
//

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
    }
}
