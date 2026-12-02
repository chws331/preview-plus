//
//  PreviewTargetClassifierTests.swift
//  PreviewPlusTests
//

import Foundation
import PreviewCore
import Testing

@Suite("Preview Target Classifier")
struct PreviewTargetClassifierTests {
    @Test("Classifies folders, packages, and archives")
    func foldersPackagesAndArchives() {
        #expect(PreviewTargetClassifier.classify(
            url: URL(fileURLWithPath: "/tmp/Work"),
            isDirectory: true,
            isPackage: false
        ) == .folder)

        #expect(PreviewTargetClassifier.classify(
            url: URL(fileURLWithPath: "/Applications/Notes.app"),
            isDirectory: true,
            isPackage: true
        ) == .unsupportedPackage)

        #expect(PreviewTargetClassifier.classify(
            url: URL(fileURLWithPath: "/tmp/bundle.tar.gz"),
            isDirectory: false,
            isPackage: false
        ) == .archive(.tarGzip))

        #expect(PreviewTargetClassifier.classify(
            url: URL(fileURLWithPath: "/tmp/archive.7z"),
            isDirectory: false,
            isPackage: false
        ) == .archive(.sevenZip))
    }

    @Test("Classifies Markdown, Code, and Data formats distinctly")
    func markdownCodeAndDataFormats() {
        #expect(PreviewTargetClassifier.classify(
            url: URL(fileURLWithPath: "/tmp/README.md"),
            isDirectory: false,
            isPackage: false
        ) == .markdown)

        #expect(PreviewTargetClassifier.classify(
            url: URL(fileURLWithPath: "/tmp/component.mdx"),
            isDirectory: false,
            isPackage: false
        ) == .markdown)

        #expect(PreviewTargetClassifier.classify(
            url: URL(fileURLWithPath: "/tmp/Dockerfile"),
            isDirectory: false,
            isPackage: false
        ) == .code(languageID: "dockerfile"))

        #expect(PreviewTargetClassifier.classify(
            url: URL(fileURLWithPath: "/tmp/.env.local"),
            isDirectory: false,
            isPackage: false
        ) == .code(languageID: "dotenv"))

        #expect(PreviewTargetClassifier.classify(
            url: URL(fileURLWithPath: "/tmp/config.json"),
            isDirectory: false,
            isPackage: false
        ) == .data(.json))

        #expect(PreviewTargetClassifier.classify(
            url: URL(fileURLWithPath: "/tmp/events.jsonl"),
            isDirectory: false,
            isPackage: false
        ) == .data(.jsonLines))

        #expect(PreviewTargetClassifier.classify(
            url: URL(fileURLWithPath: "/tmp/table.tsv"),
            isDirectory: false,
            isPackage: false
        ) == .data(.tsv))

        #expect(PreviewTargetClassifier.classify(
            url: URL(fileURLWithPath: "/tmp/table.csv"),
            isDirectory: false,
            isPackage: false
        ) == .unsupportedPackage)

        #expect(PreviewTargetClassifier.classify(
            url: URL(fileURLWithPath: "/tmp/data.sqlite"),
            isDirectory: false,
            isPackage: false
        ) == .data(.sqlite))
    }
}
