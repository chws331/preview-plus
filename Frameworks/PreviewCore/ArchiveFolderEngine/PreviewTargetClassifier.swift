//
//  PreviewTargetClassifier.swift
//  PreviewCore
//

import Foundation
import UniformTypeIdentifiers

public enum PreviewArchiveFormat: String, CaseIterable, Equatable, Sendable {
    case zip
    case rar
    case sevenZip
    case tar
    case tarGzip
    case tarBzip2
    case tarXZ
    case gzip
    case bzip2
    case xz

    public var badgeTitle: String {
        switch self {
        case .zip: return "ZIP"
        case .rar: return "RAR"
        case .sevenZip: return "7Z"
        case .tar: return "TAR"
        case .tarGzip: return "TAR.GZ"
        case .tarBzip2: return "TAR.BZ2"
        case .tarXZ: return "TAR.XZ"
        case .gzip: return "GZ"
        case .bzip2: return "BZ2"
        case .xz: return "XZ"
        }
    }

    public var isSingleFileCompression: Bool {
        switch self {
        case .gzip, .bzip2, .xz:
            return true
        case .zip, .rar, .sevenZip, .tar, .tarGzip, .tarBzip2, .tarXZ:
            return false
        }
    }
}

public enum PreviewDataFormat: String, CaseIterable, Equatable, Sendable {
    case json
    case jsonLines
    case plist
    case csv
    case tsv
    case sqlite

    public var badgeTitle: String {
        switch self {
        case .json: return "JSON"
        case .jsonLines: return "JSONL"
        case .plist: return "PLIST"
        case .csv: return "CSV"
        case .tsv: return "TSV"
        case .sqlite: return "SQLITE"
        }
    }
}

public enum PreviewTarget: Equatable, Sendable {
    case folder
    case archive(PreviewArchiveFormat)
    case markdown
    case code(languageID: String)
    case data(PreviewDataFormat)
    case unsupportedPackage
}

public enum PreviewTargetClassifier {
    public static let markdownExtensions: Set<String> = [
        "md", "markdown", "mdown", "mkd", "mkdn", "mdwn", "mdtxt", "mdtext", "mdx"
    ]

    public static let specialCodeFilenames: [String: String] = [
        "dockerfile": "dockerfile",
        "makefile": "makefile",
        "gnumakefile": "makefile",
        "procfile": "bash",
        "gemfile": "ruby",
        "rakefile": "ruby",
        "podfile": "ruby",
        "fastfile": "ruby",
        "vagrantfile": "ruby",
        "brewfile": "ruby",
        "cmakelists.txt": "cmake",
        ".env": "dotenv",
        ".gitignore": "dotenv",
        ".gitattributes": "dotenv",
        ".dockerignore": "dotenv",
        ".zshrc": "bash",
        ".bashrc": "bash",
        ".bash_profile": "bash",
        ".zprofile": "bash",
        ".profile": "bash",
        ".editorconfig": "ini",
    ]

    public static let codeExtensionToLanguage: [String: String] = [
        "swift": "swift",
        "c": "c",
        "h": "c",
        "cpp": "cpp",
        "cc": "cpp",
        "cxx": "cpp",
        "hpp": "cpp",
        "hh": "cpp",
        "hxx": "cpp",
        "m": "objective-c",
        "mm": "objective-c",
        "cs": "csharp",
        "java": "java",
        "kt": "kotlin",
        "kts": "kotlin",
        "go": "go",
        "rs": "rust",
        "py": "python",
        "pyi": "python",
        "rb": "ruby",
        "js": "javascript",
        "mjs": "javascript",
        "cjs": "javascript",
        "jsx": "javascript",
        "ts": "typescript",
        "mts": "typescript",
        "cts": "typescript",
        "tsx": "typescript",
        "html": "html",
        "htm": "html",
        "xml": "xml",
        "svg": "xml",
        "xsl": "xml",
        "css": "css",
        "scss": "css",
        "sass": "css",
        "less": "css",
        "sh": "bash",
        "bash": "bash",
        "zsh": "bash",
        "fish": "bash",
        "ps1": "bash",
        "sql": "sql",
        "yaml": "yaml",
        "yml": "yaml",
        "toml": "toml",
        "hcl": "hcl",
        "tf": "hcl",
        "tfvars": "hcl",
        "ini": "ini",
        "cfg": "ini",
        "conf": "ini",
        "env": "dotenv",
        "properties": "ini",
        "dockerfile": "dockerfile",
        "makefile": "makefile",
        "mk": "makefile",
        "pl": "perl",
        "pm": "perl",
        "php": "php",
        "lua": "lua",
        "r": "r",
        "dart": "dart",
        "scala": "scala",
        "zig": "zig",
        "graphql": "graphql",
        "gql": "graphql",
        "proto": "proto",
        "diff": "diff",
        "patch": "diff",
        "log": "log",
        "txt": "text",
        "text": "text",
        "xcconfig": "ini",
        "entitlements": "xml",
        "pbxproj": "text",
    ]

    public static func classify(url: URL) -> PreviewTarget {
        let values = try? url.resourceValues(forKeys: [
            .isDirectoryKey,
            .isPackageKey,
            .contentTypeKey
        ])
        return classify(
            url: url,
            isDirectory: values?.isDirectory ?? false,
            isPackage: values?.isPackage ?? false,
            contentType: values?.contentType
        )
    }

    public static func classify(
        url: URL,
        isDirectory: Bool,
        isPackage: Bool,
        contentType: UTType? = nil
    ) -> PreviewTarget {
        if isDirectory {
            return isPackage ? .unsupportedPackage : .folder
        }

        if let archiveFormat = archiveFormat(forFilename: url.lastPathComponent, contentType: contentType) {
            return .archive(archiveFormat)
        }

        if isMarkdown(url: url, contentType: contentType) {
            return .markdown
        }

        if let dataFormat = classifyData(url: url, contentType: contentType) {
            return .data(dataFormat)
        }

        if let languageID = classifyCode(url: url, contentType: contentType) {
            return .code(languageID: languageID)
        }

        return .unsupportedPackage
    }

    public static func isMarkdown(url: URL, contentType: UTType? = nil) -> Bool {
        let ext = url.pathExtension.lowercased()
        if markdownExtensions.contains(ext) {
            return true
        }
        if let contentType {
            if let md = UTType("net.daringfireball.markdown"), contentType.conforms(to: md) {
                return true
            }
            if let ia = UTType("net.ia.markdown"), contentType.conforms(to: ia) {
                return true
            }
            if let pub = UTType("public.markdown"), contentType.conforms(to: pub) {
                return true
            }
        }
        return false
    }

    public static func classifyData(url: URL, contentType: UTType? = nil) -> PreviewDataFormat? {
        let ext = url.pathExtension.lowercased()
        switch ext {
        case "json", "jsonc", "json5", "geojson":
            return .json
        case "jsonl", "ndjson":
            return .jsonLines
        case "plist":
            return .plist
        case "csv":
            return .csv
        case "tsv", "tab":
            return .tsv
        case "sqlite", "sqlite3", "db", "db3":
            return .sqlite
        default:
            break
        }

        guard let contentType else { return nil }
        if contentType.conforms(to: .json) {
            return .json
        }
        if contentType.conforms(to: .propertyList) {
            return .plist
        }
        if contentType.conforms(to: .commaSeparatedText) {
            return .csv
        }
        if contentType.conforms(to: .tabSeparatedText) {
            return .tsv
        }
        if let sqliteType = UTType("app.previewplus.sqlite"), contentType.conforms(to: sqliteType) {
            return .sqlite
        }
        return nil
    }

    public static func classifyCode(url: URL, contentType: UTType? = nil) -> String? {
        let filename = url.lastPathComponent.lowercased()
        if let special = specialCodeFilenames[filename] {
            return special
        }
        if filename.hasPrefix(".env.") {
            return "dotenv"
        }
        if filename.hasPrefix("dockerfile.") {
            return "dockerfile"
        }

        let ext = url.pathExtension.lowercased()
        if let mapped = codeExtensionToLanguage[ext] {
            return mapped
        }

        if let contentType {
            if contentType.conforms(to: .swiftSource) { return "swift" }
            if contentType.conforms(to: .cSource) || contentType.conforms(to: .cHeader) { return "c" }
            if contentType.conforms(to: .cPlusPlusSource) || contentType.conforms(to: .cPlusPlusHeader) { return "cpp" }
            if contentType.conforms(to: .objectiveCSource) || contentType.conforms(to: .objectiveCPlusPlusSource) {
                return "objective-c"
            }
            if contentType.conforms(to: .pythonScript) { return "python" }
            if contentType.conforms(to: .rubyScript) { return "ruby" }
            if contentType.conforms(to: .shellScript) { return "bash" }
            if contentType.conforms(to: .javaScript) { return "javascript" }
            if contentType.conforms(to: .xml) { return "xml" }
            if contentType.conforms(to: .yaml) { return "yaml" }
            if contentType.conforms(to: .log) { return "log" }
            if contentType.conforms(to: .sourceCode) || contentType.conforms(to: .script) {
                return "text"
            }
        }
        return nil
    }

    public static func archiveFormat(forFilename filename: String, contentType: UTType? = nil) -> PreviewArchiveFormat? {
        let lower = filename.lowercased()

        if lower.hasSuffix(".tar.gz") || lower.hasSuffix(".tgz") {
            return .tarGzip
        }
        if lower.hasSuffix(".tar.bz2") || lower.hasSuffix(".tbz2") || lower.hasSuffix(".tbz") {
            return .tarBzip2
        }
        if lower.hasSuffix(".tar.xz") || lower.hasSuffix(".txz") {
            return .tarXZ
        }

        let ext = (lower as NSString).pathExtension
        switch ext {
        case "zip":
            return .zip
        case "rar":
            return .rar
        case "7z":
            return .sevenZip
        case "tar":
            return .tar
        case "gz", "gzip":
            return .gzip
        case "bz2", "bzip2":
            return .bzip2
        case "xz":
            return .xz
        default:
            break
        }

        guard let contentType else { return nil }
        if let rarType = UTType("com.rarlab.rar-archive"), contentType.conforms(to: rarType) {
            return .rar
        }
        if let sevenZipType = UTType("org.7-zip.7-zip-archive"), contentType.conforms(to: sevenZipType) {
            return .sevenZip
        }
        if let tarGzType = UTType("org.gnu.gnu-zip-tar-archive"), contentType.conforms(to: tarGzType) {
            return .tarGzip
        }
        if let tarBz2Type = UTType("org.bzip.bzip2-tar-archive"), contentType.conforms(to: tarBz2Type) {
            return .tarBzip2
        }
        if let tarXzType = UTType("org.tukaani.xz-tar-archive"), contentType.conforms(to: tarXzType) {
            return .tarXZ
        }
        if let tarType = UTType("public.tar-archive"), contentType.conforms(to: tarType) {
            return .tar
        }
        if let xzType = UTType("org.tukaani.xz-archive"), contentType.conforms(to: xzType) {
            return .xz
        }
        if contentType.conforms(to: .zip) {
            return .zip
        }
        if contentType.conforms(to: .gzip) {
            return .gzip
        }
        if contentType.conforms(to: .bz2) {
            return .bzip2
        }
        return nil
    }

    public static func inferredInnerFilename(for archiveFilename: String, format: PreviewArchiveFormat) -> String {
        let trimmed: String
        let lower = archiveFilename.lowercased()
        switch format {
        case .gzip where lower.hasSuffix(".gzip"):
            trimmed = String(archiveFilename.dropLast(5))
        case .gzip where lower.hasSuffix(".gz"):
            trimmed = String(archiveFilename.dropLast(3))
        case .bzip2 where lower.hasSuffix(".bzip2"):
            trimmed = String(archiveFilename.dropLast(6))
        case .bzip2 where lower.hasSuffix(".bz2"):
            trimmed = String(archiveFilename.dropLast(4))
        case .xz where lower.hasSuffix(".xz"):
            trimmed = String(archiveFilename.dropLast(3))
        default:
            trimmed = (archiveFilename as NSString).deletingPathExtension
        }
        return trimmed.isEmpty ? archiveFilename : trimmed
    }
}
