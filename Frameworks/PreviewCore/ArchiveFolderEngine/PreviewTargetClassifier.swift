//
//  PreviewTargetClassifier.swift
//  PreviewCore
//

import Foundation
import UniformTypeIdentifiers

public enum PreviewArchiveFormat: String, CaseIterable, Equatable, Sendable {
    case zip
    case ipa
    case apk
    case aab
    case jar
    case war
    case ear
    case whl
    case vsix
    case xpi
    case crx
    case nupkg
    case rar
    case sevenZip
    case tar
    case tarGzip
    case tarBzip2
    case tarXZ
    case tarLZMA
    case tarLzip
    case tarCompress
    case gzip
    case bzip2
    case xz
    case lzma
    case lzip
    case compress
    case pkg
    case xar
    case iso
    case deb
    case rpm
    case cab
    case cpio
    case lha

    public var badgeTitle: String {
        switch self {
        case .zip: return "ZIP"
        case .ipa: return "IPA"
        case .apk: return "APK"
        case .aab: return "AAB"
        case .jar: return "JAR"
        case .war: return "WAR"
        case .ear: return "EAR"
        case .whl: return "WHL"
        case .vsix: return "VSIX"
        case .xpi: return "XPI"
        case .crx: return "CRX"
        case .nupkg: return "NUPKG"
        case .rar: return "RAR"
        case .sevenZip: return "7Z"
        case .tar: return "TAR"
        case .tarGzip: return "TAR.GZ"
        case .tarBzip2: return "TAR.BZ2"
        case .tarXZ: return "TAR.XZ"
        case .tarLZMA: return "TAR.LZMA"
        case .tarLzip: return "TAR.LZ"
        case .tarCompress: return "TAR.Z"
        case .gzip: return "GZ"
        case .bzip2: return "BZ2"
        case .xz: return "XZ"
        case .lzma: return "LZMA"
        case .lzip: return "LZ"
        case .compress: return "Z"
        case .pkg: return "PKG"
        case .xar: return "XAR"
        case .iso: return "ISO"
        case .deb: return "DEB"
        case .rpm: return "RPM"
        case .cab: return "CAB"
        case .cpio: return "CPIO"
        case .lha: return "LHA"
        }
    }

    public var isSingleFileCompression: Bool {
        switch self {
        case .gzip, .bzip2, .xz, .lzma, .lzip, .compress:
            return true
        case .zip, .ipa, .apk, .aab, .jar, .war, .ear, .whl, .vsix, .xpi, .crx, .nupkg,
             .rar, .sevenZip, .tar, .tarGzip, .tarBzip2, .tarXZ, .tarLZMA, .tarLzip, .tarCompress,
             .pkg, .xar, .iso, .deb, .rpm, .cab, .cpio, .lha:
            return false
        }
    }
}

public enum PreviewDataFormat: String, CaseIterable, Equatable, Sendable {
    case json
    case jsonLines
    case plist
    case tsv
    case psv
    case dsv
    case sqlite
    case provisioningProfile

    public var badgeTitle: String {
        switch self {
        case .json: return "JSON"
        case .jsonLines: return "JSONL"
        case .plist: return "PLIST"
        case .tsv: return "TSV"
        case .psv: return "PSV"
        case .dsv: return "DSV"
        case .sqlite: return "SQLITE"
        case .provisioningProfile: return "PROFILE"
        }
    }
}

public enum PreviewTarget: Equatable, Sendable {
    case folder
    case archive(PreviewArchiveFormat)
    case markdown
    case mermaid
    case jupyterNotebook
    case code(languageID: String)
    case data(PreviewDataFormat)
    case unsupportedPackage
}

public enum PreviewTargetClassifier {
    public static let markdownExtensions: Set<String> = [
        "md", "markdown", "mdown", "mkd", "mkdn", "mdwn", "mdtxt", "mdtext", "mdx"
    ]

    public static let mermaidExtensions: Set<String> = [
        "mmd", "mermaid"
    ]

    public static let jupyterNotebookExtensions: Set<String> = [
        "ipynb"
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
        "xml": "xml",
        "xsl": "xml",
        "xslt": "xml",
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
        "make": "makefile",
        "mak": "makefile",
        "gmk": "makefile",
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
        "xcconfig": "ini",
        "entitlements": "xml",
        "pbxproj": "text",
        "strings": "strings",
        "vue": "vue",
        "svelte": "svelte",
        "astro": "astro",
        "prisma": "prisma",
        "nix": "nix",
        "cue": "cue",
        "sol": "solidity",
        "thrift": "thrift",
        "fbs": "flatbuffers",
        "metal": "metal",
        "glsl": "glsl",
        "hlsl": "hlsl",
        "wgsl": "wgsl",
        "ex": "elixir",
        "exs": "elixir",
        "erl": "erlang",
        "hs": "haskell",
        "ml": "ocaml",
        "mli": "ocaml",
        "clj": "clojure",
        "cljs": "clojure",
        "groovy": "groovy",
        "gradle": "gradle",
        "cmake": "cmake",
        "bat": "batch",
        "cmd": "batch",
        "vim": "vim",
        "jq": "jq",
        "awk": "awk",
        "wat": "wat",
        "tex": "latex",
        "bib": "bibtex",
        "rst": "rst",
        "adoc": "asciidoc",
        "org": "org",
        "typ": "typst",
        "http": "http",
        "rest": "http",
        "srt": "srt",
        "vtt": "vtt",
        "ass": "ass",
        "ssa": "ass",
        "lrc": "lrc",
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

        if isMermaid(url: url, contentType: contentType) {
            return .mermaid
        }

        if isJupyterNotebook(url: url, contentType: contentType) {
            return .jupyterNotebook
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
            if let unknownMD = UTType("com.unknown.md"), contentType.conforms(to: unknownMD) {
                return true
            }
            if let mdx = UTType("com.mdxjs.mdx"), contentType.conforms(to: mdx) {
                return true
            }
        }
        return false
    }

    public static func isMermaid(url: URL, contentType: UTType? = nil) -> Bool {
        let ext = url.pathExtension.lowercased()
        if mermaidExtensions.contains(ext) {
            return true
        }
        if let contentType,
           let mmdType = UTType("app.previewplus.mermaid"),
           contentType.conforms(to: mmdType) {
            return true
        }
        return false
    }

    public static func isJupyterNotebook(url: URL, contentType: UTType? = nil) -> Bool {
        let ext = url.pathExtension.lowercased()
        if jupyterNotebookExtensions.contains(ext) {
            return true
        }
        if let contentType {
            for identifier in ["app.previewplus.jupyter-notebook", "org.jupyter.notebook", "com.jupyter.notebook"] {
                if let nbType = UTType(identifier), contentType.conforms(to: nbType) {
                    return true
                }
            }
        }
        return false
    }

    public static func classifyData(url: URL, contentType: UTType? = nil) -> PreviewDataFormat? {
        let ext = url.pathExtension.lowercased()
        if ext == "entitlements" {
            return nil
        }
        switch ext {
        case "json", "jsonc", "json5", "geojson", "har", "topojson", "avsc", "resolved":
            return .json
        case "jsonl", "ndjson":
            return .jsonLines
        case "plist", "stringsdict":
            return .plist
        case "tsv", "tab":
            return .tsv
        case "psv":
            return .psv
        case "dsv":
            return .dsv
        case "sqlite", "sqlite3", "db", "db3", "gpkg", "mbtiles", "sqlitedb", "s3db", "sl3":
            return .sqlite
        case "mobileprovision", "provisionprofile":
            return .provisioningProfile
        default:
            break
        }

        guard let contentType else { return nil }
        if let entitlementsType = UTType("com.apple.xcode.entitlements-property-list"),
           contentType.conforms(to: entitlementsType) {
            return nil
        }
        if contentType.conforms(to: .json) {
            return .json
        }
        if let jsonlType = UTType("app.previewplus.jsonl"), contentType.conforms(to: jsonlType) {
            return .jsonLines
        }
        if let ndjsonType = UTType("public.ndjson"), contentType.conforms(to: ndjsonType) {
            return .jsonLines
        }
        if contentType.conforms(to: .propertyList) {
            return .plist
        }
        if contentType.conforms(to: .tabSeparatedText) {
            return .tsv
        }
        if let delimitedType = UTType("app.previewplus.delimited"), contentType.conforms(to: delimitedType) {
            return .dsv
        }
        if let sqliteType = UTType("app.previewplus.sqlite"), contentType.conforms(to: sqliteType) {
            return .sqlite
        }
        if let mobileProvision = UTType("com.apple.mobileprovision"), contentType.conforms(to: mobileProvision) {
            return .provisioningProfile
        }
        if let provisionProfile = UTType("com.apple.provisionprofile"), contentType.conforms(to: provisionProfile) {
            return .provisioningProfile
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
            if contentType.conforms(to: .html) || contentType.conforms(to: .svg) {
                return nil
            }
            if contentType.conforms(to: .swiftSource) { return "swift" }
            if contentType.conforms(to: .cSource) || contentType.conforms(to: .cHeader) { return "c" }
            if contentType.conforms(to: .cPlusPlusSource) || contentType.conforms(to: .cPlusPlusHeader) { return "cpp" }
            if contentType.conforms(to: .objectiveCSource) || contentType.conforms(to: .objectiveCPlusPlusSource) {
                return "objective-c"
            }
            if contentType.conforms(to: .pythonScript) { return "python" }
            if contentType.conforms(to: .rubyScript) { return "ruby" }
            if let perlType = UTType("public.perl-script"), contentType.conforms(to: perlType) { return "perl" }
            if let phpType = UTType("public.php-script"), contentType.conforms(to: phpType) { return "php" }
            if contentType.conforms(to: .shellScript) { return "bash" }
            if contentType.conforms(to: .javaScript) { return "javascript" }
            if let cssType = UTType("public.css"), contentType.conforms(to: cssType) { return "css" }
            if let entitlementsType = UTType("com.apple.xcode.entitlements-property-list"),
               contentType.conforms(to: entitlementsType) {
                return "xml"
            }
            if let metalType = UTType("com.apple.metal"), contentType.conforms(to: metalType) { return "metal" }
            if let glslType = UTType("org.khronos.glsl-source"), contentType.conforms(to: glslType) { return "glsl" }
            if let hlslType = UTType("com.microsoft.hlsl"), contentType.conforms(to: hlslType) { return "hlsl" }
            if let protoType = UTType("public.protobuf-source"), contentType.conforms(to: protoType) { return "proto" }
            if let makeType = UTType("public.make-source"), contentType.conforms(to: makeType) {
                return "makefile"
            }
            if let javaType = UTType("com.sun.java-source"), contentType.conforms(to: javaType) {
                return "java"
            }
            if let sqlType = UTType("org.iso.sql"), contentType.conforms(to: sqlType) {
                return "sql"
            }
            if let tsType = UTType("com.microsoft.typescript"), contentType.conforms(to: tsType) {
                return "typescript"
            }
            if let tomlType = UTType("public.toml"), contentType.conforms(to: tomlType) {
                return "toml"
            }
            if let iniType = UTType("com.microsoft.ini"), contentType.conforms(to: iniType) {
                return "ini"
            }
            if let xcconfigType = UTType("com.apple.xcode.configsettings"), contentType.conforms(to: xcconfigType) {
                return "ini"
            }
            if let patchType = UTType("public.patch-file"), contentType.conforms(to: patchType) {
                return "diff"
            }
            if let stringsType = UTType("com.apple.xcode.strings-text"), contentType.conforms(to: stringsType) {
                return "strings"
            }
            if let vttType = UTType("org.w3.webvtt"), contentType.conforms(to: vttType) {
                return "vtt"
            }
            if let pbxprojType = UTType("com.apple.xcode.projectdata"), contentType.conforms(to: pbxprojType) {
                return "text"
            }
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
        if lower.hasSuffix(".tar.lzma") || lower.hasSuffix(".tlz") {
            return .tarLZMA
        }
        if lower.hasSuffix(".tar.lz") {
            return .tarLzip
        }
        if lower.hasSuffix(".tar.z") || lower.hasSuffix(".taz") {
            return .tarCompress
        }

        let ext = (lower as NSString).pathExtension
        switch ext {
        case "zip":
            return .zip
        case "ipa":
            return .ipa
        case "apk":
            return .apk
        case "aab":
            return .aab
        case "jar":
            return .jar
        case "war":
            return .war
        case "ear":
            return .ear
        case "whl":
            return .whl
        case "vsix":
            return .vsix
        case "xpi":
            return .xpi
        case "crx":
            return .crx
        case "nupkg":
            return .nupkg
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
        case "lzma":
            return .lzma
        case "lz":
            return .lzip
        case "z":
            return .compress
        case "pkg":
            return .pkg
        case "xar":
            return .xar
        case "iso":
            return .iso
        case "deb":
            return .deb
        case "rpm":
            return .rpm
        case "cab":
            return .cab
        case "cpio":
            return .cpio
        case "lha", "lzh":
            return .lha
        default:
            break
        }

        guard let contentType else { return nil }
        let contentTypeMappings: [(String, PreviewArchiveFormat)] = [
            ("com.rarlab.rar-archive", .rar),
            ("org.7-zip.7-zip-archive", .sevenZip),
            ("org.gnu.gnu-zip-tar-archive", .tarGzip),
            ("public.tar-bzip2-archive", .tarBzip2),
            ("org.tukaani.tar-xz-archive", .tarXZ),
            ("org.tukaani.xz-tar-archive", .tarXZ),
            ("app.previewplus.archive.tar-lzma", .tarLZMA),
            ("public.lzip-tar-archive", .tarLzip),
            ("app.previewplus.archive.tar-compress", .tarCompress),
            ("public.tar-archive", .tar),
            ("org.tukaani.xz-archive", .xz),
            ("org.tukaani.lzma-archive", .lzma),
            ("public.lzip-archive", .lzip),
            ("public.z-archive", .compress),
            ("app.previewplus.archive.bzip2", .bzip2),
            ("com.apple.itunes.ipa", .ipa),
            ("public.archive.apk", .apk),
            ("com.sun.java-archive", .jar),
            ("com.sun.web-application-archive", .war),
            ("app.previewplus.archive.zip-package", .zip),
            ("com.apple.installer-package-archive", .pkg),
            ("com.apple.xar-archive", .xar),
            ("public.iso-image", .iso),
            ("app.previewplus.archive.deb", .deb),
            ("app.previewplus.archive.rpm", .rpm),
            ("com.microsoft.cab", .cab),
            ("public.cpio-archive", .cpio),
            ("public.archive.lha", .lha),
        ]
        for (uti, format) in contentTypeMappings {
            if let targetType = UTType(uti), contentType.conforms(to: targetType) {
                return format
            }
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
        case .lzma where lower.hasSuffix(".lzma"):
            trimmed = String(archiveFilename.dropLast(5))
        case .lzip where lower.hasSuffix(".lz"):
            trimmed = String(archiveFilename.dropLast(3))
        case .compress where lower.hasSuffix(".z"):
            trimmed = String(archiveFilename.dropLast(2))
        default:
            trimmed = (archiveFilename as NSString).deletingPathExtension
        }
        return trimmed.isEmpty ? archiveFilename : trimmed
    }
}
