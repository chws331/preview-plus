//
//  CodeLanguageCatalog.swift
//  CodeQuickLook
//

import Foundation
import PreviewCore

enum CodeSyntaxFamily: String, Equatable, Sendable {
    case cLike
    case scriptHash
    case markup
    case keyValue
    case sql
    case diff
    case log
    case plain
}

struct CodeLanguageDescriptor: Identifiable, Equatable, Sendable {
    let id: String
    let displayName: String
    let badge: String
    let family: CodeSyntaxFamily
    let keywords: Set<String>
    let typeKeywords: Set<String>
}

enum CodeLanguageCatalog {
    private static let cLikeTypes: Set<String> = [
        "String", "Int", "Int8", "Int16", "Int32", "Int64", "UInt", "Double", "Float", "Bool",
        "Character", "Data", "Date", "URL", "UUID", "Array", "Dictionary", "Set", "Result",
        "Error", "Task", "Actor", "Sendable", "Codable", "Equatable", "Hashable", "View",
        "NSView", "NSColor", "NSFont", "NSObject", "void", "size_t", "uint8_t", "uint32_t",
        "uint64_t", "int32_t", "int64_t", "usize", "isize", "i32", "i64", "u32", "u64",
        "Option", "Vec", "Promise", "Record", "Partial", "Readonly", "any", "unknown", "never",
        "boolean", "number", "string", "object"
    ]

    static let descriptors: [String: CodeLanguageDescriptor] = [
        "swift": CodeLanguageDescriptor(
            id: "swift", displayName: "Swift", badge: "SWIFT", family: .cLike,
            keywords: [
                "actor", "as", "associatedtype", "async", "await", "break", "case", "catch",
                "class", "continue", "default", "defer", "deinit", "do", "else", "enum",
                "extension", "fallthrough", "false", "fileprivate", "final", "for", "func",
                "guard", "if", "import", "in", "init", "inout", "internal", "is", "isolated",
                "let", "mutating", "nil", "nonisolated", "open", "operator", "override",
                "private", "protocol", "public", "repeat", "rethrows", "return", "self", "Self",
                "some", "static", "struct", "subscript", "super", "switch", "throw", "throws",
                "true", "try", "typealias", "var", "where", "while", "consuming", "borrowing",
                "package"
            ],
            typeKeywords: cLikeTypes
        ),
        "c": CodeLanguageDescriptor(
            id: "c", displayName: "C", badge: "C", family: .cLike,
            keywords: [
                "auto", "break", "case", "char", "const", "continue", "default", "do", "double",
                "else", "enum", "extern", "float", "for", "goto", "if", "inline", "int", "long",
                "register", "restrict", "return", "short", "signed", "sizeof", "static", "struct",
                "switch", "typedef", "union", "unsigned", "void", "volatile", "while", "NULL",
                "true", "false"
            ],
            typeKeywords: cLikeTypes
        ),
        "cpp": CodeLanguageDescriptor(
            id: "cpp", displayName: "C++", badge: "C++", family: .cLike,
            keywords: [
                "alignas", "alignof", "auto", "bool", "break", "case", "catch", "char", "class",
                "const", "constexpr", "consteval", "continue", "co_await", "co_return", "co_yield",
                "decltype", "default", "delete", "do", "double", "else", "enum", "explicit",
                "export", "extern", "false", "final", "float", "for", "friend", "if", "inline",
                "int", "long", "mutable", "namespace", "new", "noexcept", "nullptr", "operator",
                "override", "private", "protected", "public", "return", "short", "signed", "sizeof",
                "static", "static_assert", "struct", "switch", "template", "this", "throw", "true",
                "try", "typedef", "typename", "union", "unsigned", "using", "virtual", "void",
                "volatile", "while"
            ],
            typeKeywords: cLikeTypes
        ),
        "objective-c": CodeLanguageDescriptor(
            id: "objective-c", displayName: "Objective-C", badge: "OBJC", family: .cLike,
            keywords: [
                "@interface", "@implementation", "@end", "@property", "@synthesize", "@dynamic",
                "@protocol", "@selector", "@autoreleasepool", "@try", "@catch", "@finally", "@throw",
                "YES", "NO", "nil", "Nil", "NULL", "id", "BOOL", "Class", "SEL", "IMP", "self",
                "super", "if", "else", "for", "while", "do", "switch", "case", "default", "return",
                "break", "continue", "const", "static", "void", "struct", "typedef", "enum", "sizeof"
            ],
            typeKeywords: cLikeTypes
        ),
        "javascript": CodeLanguageDescriptor(
            id: "javascript", displayName: "JavaScript", badge: "JS", family: .cLike,
            keywords: [
                "async", "await", "break", "case", "catch", "class", "const", "continue",
                "debugger", "default", "delete", "do", "else", "export", "extends", "false",
                "finally", "for", "from", "function", "if", "import", "in", "instanceof", "let",
                "new", "null", "of", "return", "static", "super", "switch", "this", "throw",
                "true", "try", "typeof", "undefined", "var", "void", "while", "with", "yield"
            ],
            typeKeywords: cLikeTypes
        ),
        "typescript": CodeLanguageDescriptor(
            id: "typescript", displayName: "TypeScript", badge: "TS", family: .cLike,
            keywords: [
                "abstract", "as", "async", "await", "break", "case", "catch", "class", "const",
                "continue", "declare", "default", "delete", "do", "else", "enum", "export",
                "extends", "false", "finally", "for", "from", "function", "if", "implements",
                "import", "in", "infer", "instanceof", "interface", "is", "keyof", "let",
                "module", "namespace", "new", "null", "of", "override", "private", "protected",
                "public", "readonly", "return", "satisfies", "static", "super", "switch", "this",
                "throw", "true", "try", "type", "typeof", "undefined", "var", "void", "while",
                "yield"
            ],
            typeKeywords: cLikeTypes
        ),
        "python": CodeLanguageDescriptor(
            id: "python", displayName: "Python", badge: "PY", family: .scriptHash,
            keywords: [
                "False", "None", "True", "and", "as", "assert", "async", "await", "break",
                "class", "continue", "def", "del", "elif", "else", "except", "finally", "for",
                "from", "global", "if", "import", "in", "is", "lambda", "match", "case",
                "nonlocal", "not", "or", "pass", "raise", "return", "try", "while", "with",
                "yield", "self"
            ],
            typeKeywords: ["int", "float", "str", "bool", "list", "dict", "set", "tuple", "bytes", "Any", "Optional"]
        ),
        "ruby": CodeLanguageDescriptor(
            id: "ruby", displayName: "Ruby", badge: "RB", family: .scriptHash,
            keywords: [
                "BEGIN", "END", "alias", "and", "begin", "break", "case", "class", "def", "defined?",
                "do", "else", "elsif", "end", "ensure", "false", "for", "if", "in", "module",
                "next", "nil", "not", "or", "redo", "rescue", "retry", "return", "self", "super",
                "then", "true", "undef", "unless", "until", "when", "while", "yield", "require"
            ],
            typeKeywords: []
        ),
        "bash": CodeLanguageDescriptor(
            id: "bash", displayName: "Shell", badge: "SH", family: .scriptHash,
            keywords: [
                "if", "then", "else", "elif", "fi", "case", "esac", "for", "select", "while",
                "until", "do", "done", "in", "function", "time", "coproc", "local", "export",
                "readonly", "declare", "unset", "return", "exit", "source", "echo", "printf",
                "true", "false"
            ],
            typeKeywords: []
        ),
        "go": CodeLanguageDescriptor(
            id: "go", displayName: "Go", badge: "GO", family: .cLike,
            keywords: [
                "break", "case", "chan", "const", "continue", "default", "defer", "else",
                "fallthrough", "false", "for", "func", "go", "goto", "if", "import", "interface",
                "map", "nil", "package", "range", "return", "select", "struct", "switch", "true",
                "type", "var"
            ],
            typeKeywords: ["bool", "byte", "complex64", "complex128", "error", "float32", "float64", "int", "int8", "int16", "int32", "int64", "rune", "string", "uint", "uintptr", "any"]
        ),
        "rust": CodeLanguageDescriptor(
            id: "rust", displayName: "Rust", badge: "RS", family: .cLike,
            keywords: [
                "as", "async", "await", "break", "const", "continue", "crate", "dyn", "else",
                "enum", "extern", "false", "fn", "for", "if", "impl", "in", "let", "loop",
                "match", "mod", "move", "mut", "pub", "ref", "return", "self", "Self", "static",
                "struct", "super", "trait", "true", "type", "unsafe", "use", "where", "while"
            ],
            typeKeywords: cLikeTypes
        ),
        "java": CodeLanguageDescriptor(
            id: "java", displayName: "Java", badge: "JAVA", family: .cLike,
            keywords: [
                "abstract", "assert", "boolean", "break", "byte", "case", "catch", "char",
                "class", "const", "continue", "default", "do", "double", "else", "enum",
                "extends", "false", "final", "finally", "float", "for", "if", "implements",
                "import", "instanceof", "int", "interface", "long", "native", "new", "null",
                "package", "private", "protected", "public", "record", "return", "sealed",
                "short", "static", "strictfp", "super", "switch", "synchronized", "this",
                "throw", "throws", "transient", "true", "try", "var", "void", "volatile", "while"
            ],
            typeKeywords: cLikeTypes
        ),
        "kotlin": CodeLanguageDescriptor(
            id: "kotlin", displayName: "Kotlin", badge: "KT", family: .cLike,
            keywords: [
                "abstract", "actual", "annotation", "as", "break", "by", "catch", "class",
                "companion", "const", "constructor", "continue", "crossinline", "data", "do",
                "else", "enum", "expect", "false", "final", "finally", "for", "fun", "if",
                "import", "in", "infix", "init", "inline", "inner", "interface", "internal",
                "is", "lateinit", "noinline", "null", "object", "open", "operator", "out",
                "override", "package", "private", "protected", "public", "reified", "return",
                "sealed", "super", "suspend", "tailrec", "this", "throw", "true", "try",
                "typealias", "val", "var", "vararg", "when", "where", "while"
            ],
            typeKeywords: cLikeTypes
        ),
        "csharp": CodeLanguageDescriptor(
            id: "csharp", displayName: "C#", badge: "C#", family: .cLike,
            keywords: [
                "abstract", "as", "async", "await", "base", "bool", "break", "byte", "case",
                "catch", "char", "checked", "class", "const", "continue", "decimal", "default",
                "delegate", "do", "double", "else", "enum", "event", "explicit", "extern",
                "false", "finally", "fixed", "float", "for", "foreach", "if", "implicit", "in",
                "int", "interface", "internal", "is", "lock", "long", "namespace", "new", "null",
                "object", "operator", "out", "override", "params", "private", "protected",
                "public", "readonly", "record", "ref", "return", "sealed", "short", "sizeof",
                "static", "string", "struct", "switch", "this", "throw", "true", "try", "typeof",
                "uint", "ulong", "unchecked", "unsafe", "ushort", "using", "var", "virtual",
                "void", "volatile", "while"
            ],
            typeKeywords: cLikeTypes
        ),
        "hcl": CodeLanguageDescriptor(
            id: "hcl", displayName: "HCL / Terraform", badge: "HCL", family: .cLike,
            keywords: [
                "resource", "data", "variable", "output", "locals", "module", "provider",
                "terraform", "required_providers", "backend", "for_each", "count", "depends_on",
                "true", "false", "null", "for", "in", "if"
            ],
            typeKeywords: ["string", "number", "bool", "list", "map", "set", "object", "tuple", "any"]
        ),
        "html": CodeLanguageDescriptor(
            id: "html", displayName: "HTML", badge: "HTML", family: .markup,
            keywords: [], typeKeywords: []
        ),
        "xml": CodeLanguageDescriptor(
            id: "xml", displayName: "XML", badge: "XML", family: .markup,
            keywords: [], typeKeywords: []
        ),
        "css": CodeLanguageDescriptor(
            id: "css", displayName: "CSS", badge: "CSS", family: .cLike,
            keywords: ["@media", "@import", "@keyframes", "@supports", "@layer", "!important", "inherit", "initial", "unset", "none", "auto"],
            typeKeywords: []
        ),
        "yaml": CodeLanguageDescriptor(
            id: "yaml", displayName: "YAML", badge: "YAML", family: .keyValue,
            keywords: ["true", "false", "null", "yes", "no"], typeKeywords: []
        ),
        "toml": CodeLanguageDescriptor(
            id: "toml", displayName: "TOML", badge: "TOML", family: .keyValue,
            keywords: ["true", "false"], typeKeywords: []
        ),
        "ini": CodeLanguageDescriptor(
            id: "ini", displayName: "Config", badge: "CFG", family: .keyValue,
            keywords: ["true", "false", "yes", "no"], typeKeywords: []
        ),
        "dotenv": CodeLanguageDescriptor(
            id: "dotenv", displayName: "Environment", badge: "ENV", family: .keyValue,
            keywords: ["true", "false"], typeKeywords: []
        ),
        "dockerfile": CodeLanguageDescriptor(
            id: "dockerfile", displayName: "Dockerfile", badge: "DOCKER", family: .scriptHash,
            keywords: [
                "FROM", "RUN", "CMD", "LABEL", "MAINTAINER", "EXPOSE", "ENV", "ADD", "COPY",
                "ENTRYPOINT", "VOLUME", "USER", "WORKDIR", "ARG", "ONBUILD", "STOPSIGNAL",
                "HEALTHCHECK", "SHELL", "AS"
            ],
            typeKeywords: []
        ),
        "makefile": CodeLanguageDescriptor(
            id: "makefile", displayName: "Makefile", badge: "MAKE", family: .scriptHash,
            keywords: ["ifeq", "ifneq", "ifdef", "ifndef", "else", "endif", "include", "define", "endef", "export"],
            typeKeywords: []
        ),
        "sql": CodeLanguageDescriptor(
            id: "sql", displayName: "SQL", badge: "SQL", family: .sql,
            keywords: [
                "SELECT", "FROM", "WHERE", "INSERT", "INTO", "VALUES", "UPDATE", "SET", "DELETE",
                "CREATE", "TABLE", "INDEX", "VIEW", "DROP", "ALTER", "ADD", "PRIMARY", "KEY",
                "FOREIGN", "REFERENCES", "JOIN", "INNER", "LEFT", "RIGHT", "OUTER", "ON",
                "GROUP", "BY", "ORDER", "ASC", "DESC", "HAVING", "LIMIT", "OFFSET", "UNION",
                "ALL", "DISTINCT", "AS", "AND", "OR", "NOT", "NULL", "IS", "IN", "LIKE",
                "BETWEEN", "EXISTS", "CASE", "WHEN", "THEN", "ELSE", "END", "BEGIN", "COMMIT",
                "ROLLBACK", "TRANSACTION", "AUTOINCREMENT", "DEFAULT", "UNIQUE", "CHECK", "IF",
                "select", "from", "where", "insert", "into", "values", "update", "set", "delete",
                "create", "table", "index", "view", "drop", "alter", "primary", "key", "join",
                "left", "right", "inner", "on", "group", "by", "order", "asc", "desc", "limit",
                "as", "and", "or", "not", "null", "is", "in", "like", "distinct"
            ],
            typeKeywords: ["INTEGER", "INT", "TEXT", "REAL", "BLOB", "VARCHAR", "BOOLEAN", "DATE", "TIMESTAMP"]
        ),
        "diff": CodeLanguageDescriptor(
            id: "diff", displayName: "Diff / Patch", badge: "DIFF", family: .diff,
            keywords: [], typeKeywords: []
        ),
        "log": CodeLanguageDescriptor(
            id: "log", displayName: "Log", badge: "LOG", family: .log,
            keywords: [], typeKeywords: []
        ),
        "text": CodeLanguageDescriptor(
            id: "text", displayName: "Plain Text", badge: "TEXT", family: .plain,
            keywords: [], typeKeywords: []
        ),
    ]

    static func descriptor(forLanguageID languageID: String) -> CodeLanguageDescriptor {
        if let found = descriptors[languageID] {
            return found
        }
        return CodeLanguageDescriptor(
            id: languageID,
            displayName: languageID.uppercased(),
            badge: languageID.prefix(6).uppercased(),
            family: .cLike,
            keywords: descriptors["swift"]?.keywords ?? [],
            typeKeywords: cLikeTypes
        )
    }

    static func descriptor(for url: URL) -> CodeLanguageDescriptor {
        let languageID = PreviewTargetClassifier.classifyCode(url: url) ?? "text"
        return descriptor(forLanguageID: languageID)
    }
}
