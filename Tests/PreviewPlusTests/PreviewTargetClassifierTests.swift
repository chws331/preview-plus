//
//  PreviewTargetClassifierTests.swift
//  PreviewPlusTests
//

import Foundation
import PreviewCore
import Testing
import UniformTypeIdentifiers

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

        #expect(PreviewTargetClassifier.classify(
            url: URL(fileURLWithPath: "/tmp/App.ipa"),
            isDirectory: false,
            isPackage: false
        ) == .archive(.ipa))

        #expect(PreviewTargetClassifier.classify(
            url: URL(fileURLWithPath: "/tmp/App.apk"),
            isDirectory: false,
            isPackage: false
        ) == .archive(.apk))

        #expect(PreviewTargetClassifier.classify(
            url: URL(fileURLWithPath: "/tmp/Installer.pkg"),
            isDirectory: false,
            isPackage: false
        ) == .archive(.pkg))

        #expect(PreviewTargetClassifier.classify(
            url: URL(fileURLWithPath: "/tmp/ubuntu.iso"),
            isDirectory: false,
            isPackage: false
        ) == .archive(.iso))

        #expect(PreviewTargetClassifier.classify(
            url: URL(fileURLWithPath: "/tmp/package.deb"),
            isDirectory: false,
            isPackage: false
        ) == .archive(.deb))

        #expect(PreviewTargetClassifier.classify(
            url: URL(fileURLWithPath: "/tmp/package.rpm"),
            isDirectory: false,
            isPackage: false
        ) == .archive(.rpm))

        #expect(PreviewTargetClassifier.classify(
            url: URL(fileURLWithPath: "/tmp/archive.tar.lzma"),
            isDirectory: false,
            isPackage: false
        ) == .archive(.tarLZMA))
    }

    @Test("Classifies Markdown, Mermaid, Notebook, Code, Subtitle, and Data formats distinctly")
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
            url: URL(fileURLWithPath: "/tmp/flow.mmd"),
            isDirectory: false,
            isPackage: false
        ) == .mermaid)

        #expect(PreviewTargetClassifier.classify(
            url: URL(fileURLWithPath: "/tmp/arch.mermaid"),
            isDirectory: false,
            isPackage: false
        ) == .mermaid)

        #expect(PreviewTargetClassifier.classify(
            url: URL(fileURLWithPath: "/tmp/analysis.ipynb"),
            isDirectory: false,
            isPackage: false
        ) == .jupyterNotebook)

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
            url: URL(fileURLWithPath: "/tmp/index.ts"),
            isDirectory: false,
            isPackage: false
        ) == .code(languageID: "typescript"))

        #expect(PreviewTargetClassifier.classify(
            url: URL(fileURLWithPath: "/tmp/App.vue"),
            isDirectory: false,
            isPackage: false
        ) == .code(languageID: "vue"))

        #expect(PreviewTargetClassifier.classify(
            url: URL(fileURLWithPath: "/tmp/subtitles.srt"),
            isDirectory: false,
            isPackage: false
        ) == .code(languageID: "srt"))

        #expect(PreviewTargetClassifier.classify(
            url: URL(fileURLWithPath: "/tmp/captions.vtt"),
            isDirectory: false,
            isPackage: false
        ) == .code(languageID: "vtt"))

        #expect(PreviewTargetClassifier.classify(
            url: URL(fileURLWithPath: "/tmp/config.json"),
            isDirectory: false,
            isPackage: false
        ) == .data(.json))

        #expect(PreviewTargetClassifier.classify(
            url: URL(fileURLWithPath: "/tmp/trace.har"),
            isDirectory: false,
            isPackage: false
        ) == .data(.json))

        #expect(PreviewTargetClassifier.classify(
            url: URL(fileURLWithPath: "/tmp/events.jsonl"),
            isDirectory: false,
            isPackage: false
        ) == .data(.jsonLines))

        #expect(PreviewTargetClassifier.classify(
            url: URL(fileURLWithPath: "/tmp/events.ndjson"),
            isDirectory: false,
            isPackage: false
        ) == .data(.jsonLines))

        #expect(PreviewTargetClassifier.classify(
            url: URL(fileURLWithPath: "/tmp/table.tsv"),
            isDirectory: false,
            isPackage: false
        ) == .data(.tsv))

        #expect(PreviewTargetClassifier.classify(
            url: URL(fileURLWithPath: "/tmp/table.psv"),
            isDirectory: false,
            isPackage: false
        ) == .data(.psv))

        #expect(PreviewTargetClassifier.classify(
            url: URL(fileURLWithPath: "/tmp/table.dsv"),
            isDirectory: false,
            isPackage: false
        ) == .data(.dsv))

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

        #expect(PreviewTargetClassifier.classify(
            url: URL(fileURLWithPath: "/tmp/spatial.gpkg"),
            isDirectory: false,
            isPackage: false
        ) == .data(.sqlite))

        #expect(PreviewTargetClassifier.classify(
            url: URL(fileURLWithPath: "/tmp/dev.mobileprovision"),
            isDirectory: false,
            isPackage: false
        ) == .data(.provisioningProfile))

        #expect(PreviewTargetClassifier.classify(
            url: URL(fileURLWithPath: "/tmp/index.html"),
            isDirectory: false,
            isPackage: false
        ) == .unsupportedPackage)
        #expect(PreviewTargetClassifier.classify(
            url: URL(fileURLWithPath: "/tmp/index.html"),
            isDirectory: false,
            isPackage: false,
            contentType: .html
        ) == .unsupportedPackage)
        #expect(PreviewTargetClassifier.classify(
            url: URL(fileURLWithPath: "/tmp/page.htm"),
            isDirectory: false,
            isPackage: false,
            contentType: .html
        ) == .unsupportedPackage)
        #expect(PreviewTargetClassifier.classify(
            url: URL(fileURLWithPath: "/tmp/icon.svg"),
            isDirectory: false,
            isPackage: false
        ) == .unsupportedPackage)
        #expect(PreviewTargetClassifier.classify(
            url: URL(fileURLWithPath: "/tmp/icon.svg"),
            isDirectory: false,
            isPackage: false,
            contentType: .svg
        ) == .unsupportedPackage)
        #expect(PreviewTargetClassifier.classify(
            url: URL(fileURLWithPath: "/tmp/notes.txt"),
            isDirectory: false,
            isPackage: false
        ) == .unsupportedPackage)
        #expect(PreviewTargetClassifier.classify(
            url: URL(fileURLWithPath: "/tmp/notes.txt"),
            isDirectory: false,
            isPackage: false,
            contentType: .plainText
        ) == .unsupportedPackage)
        #expect(PreviewTargetClassifier.classify(
            url: URL(fileURLWithPath: "/tmp/notes.text"),
            isDirectory: false,
            isPackage: false
        ) == .unsupportedPackage)
        #expect(PreviewTargetClassifier.classify(
            url: URL(fileURLWithPath: "/tmp/notes.text"),
            isDirectory: false,
            isPackage: false,
            contentType: .plainText
        ) == .unsupportedPackage)

        #expect(PreviewTargetClassifier.classify(
            url: URL(fileURLWithPath: "/tmp/App.entitlements"),
            isDirectory: false,
            isPackage: false,
            contentType: UTType("com.apple.xcode.entitlements-property-list")
        ) == .code(languageID: "xml"))

        for (filename, expectedLang) in [
            ("Makefile", "makefile"),
            ("GNUmakefile", "makefile"),
            ("rules.mk", "makefile"),
            ("build.makefile", "makefile"),
            ("script.bash", "bash"),
            ("script.zsh", "bash"),
            ("Main.java", "java"),
            ("plot.r", "r"),
            ("query.sql", "sql"),
            ("transform.xsl", "xml"),
            ("transform.xslt", "xml"),
            ("app.log", "log"),
        ] {
            #expect(PreviewTargetClassifier.classify(
                url: URL(fileURLWithPath: "/tmp/\(filename)"),
                isDirectory: false,
                isPackage: false
            ) == .code(languageID: expectedLang), "Unexpected classification for \(filename)")
        }

        #expect(PreviewTargetClassifier.classify(
            url: URL(fileURLWithPath: "/tmp/map.geojson"),
            isDirectory: false,
            isPackage: false,
            contentType: UTType("public.geojson")
        ) == .data(.json))

        #expect(PreviewTargetClassifier.classify(
            url: URL(fileURLWithPath: "/tmp/config.json5"),
            isDirectory: false,
            isPackage: false
        ) == .data(.json))

        #expect(PreviewTargetClassifier.classify(
            url: URL(fileURLWithPath: "/tmp/service.proto"),
            isDirectory: false,
            isPackage: false
        ) == .code(languageID: "proto"))

        #expect(PreviewTargetClassifier.classify(
            url: URL(fileURLWithPath: "/tmp/index.php"),
            isDirectory: false,
            isPackage: false,
            contentType: UTType(filenameExtension: "php")
        ) == .code(languageID: "php"))

        #expect(PreviewTargetClassifier.classify(
            url: URL(fileURLWithPath: "/tmp/script.pl"),
            isDirectory: false,
            isPackage: false,
            contentType: UTType(filenameExtension: "pl")
        ) == .code(languageID: "perl"))

        #expect(PreviewTargetClassifier.classify(
            url: URL(fileURLWithPath: "/tmp/Localizable.stringsdict"),
            isDirectory: false,
            isPackage: false,
            contentType: UTType("com.apple.xcode.strings-dictionary")
        ) == .data(.plist))
    }

    @Test("Extension Info.plist QLSupportedContentTypes cover macOS system UTIs")
    func infoPlistSupportedContentTypesMatchSystemUTIs() throws {
        let plugInsURL = try #require(Bundle.main.builtInPlugInsURL)

        func infoPlistDetails(for extensionName: String) throws -> (rawTypes: Set<String>, importedExtensions: Set<String>) {
            let plistURL = plugInsURL
                .appendingPathComponent("\(extensionName).appex")
                .appendingPathComponent("Contents/Info.plist")
            let data = try Data(contentsOf: plistURL)
            let plist = try #require(PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any])
            let nsExt = try #require(plist["NSExtension"] as? [String: Any])
            let attrs = try #require(nsExt["NSExtensionAttributes"] as? [String: Any])
            let rawTypes = Set(try #require(attrs["QLSupportedContentTypes"] as? [String]))
            let imported = plist["UTImportedTypeDeclarations"] as? [[String: Any]] ?? []
            var importedExts = Set<String>()
            for decl in imported {
                if let tagSpec = decl["UTTypeTagSpecification"] as? [String: Any],
                   let exts = tagSpec["public.filename-extension"] as? [String] {
                    importedExts.formUnion(exts.map { $0.lowercased() })
                }
            }
            return (rawTypes, importedExts)
        }

        func isCovered(_ ext: String, in info: (rawTypes: Set<String>, importedExtensions: Set<String>)) -> Bool {
            if info.importedExtensions.contains(ext.lowercased()) {
                return true
            }
            if let ut = UTType(filenameExtension: ext), info.rawTypes.contains(ut.identifier) {
                return true
            }
            return false
        }

        let codeInfo = try infoPlistDetails(for: "CodeQuickLook")
        #expect(!codeInfo.rawTypes.contains("public.html"))
        #expect(!codeInfo.rawTypes.contains("public.svg-image"))
        #expect(!codeInfo.rawTypes.contains("public.data"))
        #expect(!codeInfo.rawTypes.contains("public.plain-text"))
        for ext in ["toml", "ini", "xcconfig", "diff", "patch", "ts", "mts", "mjs", "vtt", "metal", "glsl", "hlsl", "pbxproj", "strings", "mk", "make", "mak", "gmk", "makefile", "xsl", "xslt", "bash", "zsh", "java", "r", "sql", "entitlements", "log"] {
            #expect(isCovered(ext, in: codeInfo), "CodeQuickLook Info.plist missing coverage for .\(ext)")
        }

        let dataInfo = try infoPlistDetails(for: "DataQuickLook")
        #expect(!dataInfo.rawTypes.contains("com.apple.xml-property-list"))
        for ext in ["ndjson", "json", "geojson", "plist", "stringsdict", "tsv", "mobileprovision", "provisionprofile"] {
            #expect(isCovered(ext, in: dataInfo), "DataQuickLook Info.plist missing coverage for .\(ext)")
        }

        let archiveInfo = try infoPlistDetails(for: "ArchiveFolderQuickLook")
        for ext in ["txz", "tbz2", "pkg", "iso", "ipa", "apk", "jar", "cab", "cpio", "lzma", "lz", "Z", "bzip2", "lha", "lzh"] {
            #expect(isCovered(ext, in: archiveInfo), "ArchiveFolderQuickLook Info.plist missing coverage for .\(ext)")
        }

        let markdownInfo = try infoPlistDetails(for: "MarkdownQuickLook")
        for ext in ["md", "markdown", "mdown", "mkd", "mkdn", "mdwn", "mdtxt", "mdtext", "mdx", "mmd", "mermaid", "ipynb"] {
            #expect(isCovered(ext, in: markdownInfo), "MarkdownQuickLook Info.plist missing coverage for .\(ext)")
        }

        // Verify zero duplicate filename extensions across MarkdownQuickLook UTImportedTypeDeclarations
        let mdPlistURL = plugInsURL
            .appendingPathComponent("MarkdownQuickLook.appex")
            .appendingPathComponent("Contents/Info.plist")
        let mdPlist = try #require(PropertyListSerialization.propertyList(from: Data(contentsOf: mdPlistURL), format: nil) as? [String: Any])
        let mdImported = mdPlist["UTImportedTypeDeclarations"] as? [[String: Any]] ?? []
        var seenMDExts = Set<String>()
        for decl in mdImported {
            if let tagSpec = decl["UTTypeTagSpecification"] as? [String: Any],
               let exts = tagSpec["public.filename-extension"] as? [String] {
                for ext in exts.map({ $0.lowercased() }) {
                    #expect(!seenMDExts.contains(ext), "Duplicate UTImportedTypeDeclarations extension .\(ext) in MarkdownQuickLook")
                    seenMDExts.insert(ext)
                }
            }
        }

        // Verify QLSupportedContentTypes are mutually exclusive across all 4 extensions
        let allSets: [(String, Set<String>)] = [
            ("ArchiveFolderQuickLook", archiveInfo.rawTypes),
            ("MarkdownQuickLook", markdownInfo.rawTypes),
            ("CodeQuickLook", codeInfo.rawTypes),
            ("DataQuickLook", dataInfo.rawTypes),
        ]
        for i in 0..<allSets.count {
            for j in (i + 1)..<allSets.count {
                let overlap = allSets[i].1.intersection(allSets[j].1)
                #expect(overlap.isEmpty, "QLSupportedContentTypes overlap between \(allSets[i].0) and \(allSets[j].0): \(overlap)")
            }
        }

        // Debug builds must isolate App Group ID from Release
        #if DEBUG
        let appGroup = PreviewPreferencesStore.appGroupIdentifier()
        #expect(appGroup?.hasSuffix(".dev") == true, "Expected Debug App Group ID to carry .dev suffix, got \(appGroup ?? "nil")")
        #endif
    }
}
