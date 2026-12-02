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
    case batch
    case sql
    case diff
    case log
    case subtitle
    case http
    case latex
    case plain
}

struct CodeLanguageDescriptor: Equatable, Sendable {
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
                "BEGIN", "END", "alias", "and", "begin", "break", "case", "class", "def",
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
        "xml": CodeLanguageDescriptor(
            id: "xml", displayName: "XML", badge: "XML", family: .markup,
            keywords: [], typeKeywords: []
        ),
        "css": CodeLanguageDescriptor(
            id: "css", displayName: "CSS", badge: "CSS", family: .cLike,
            keywords: ["@media", "@import", "@keyframes", "@supports", "@layer", "inherit", "initial", "unset", "none", "auto"],
            typeKeywords: []
        ),
        "yaml": CodeLanguageDescriptor(
            id: "yaml", displayName: "YAML", badge: "YAML", family: .keyValue,
            keywords: [], typeKeywords: []
        ),
        "toml": CodeLanguageDescriptor(
            id: "toml", displayName: "TOML", badge: "TOML", family: .keyValue,
            keywords: [], typeKeywords: []
        ),
        "ini": CodeLanguageDescriptor(
            id: "ini", displayName: "Config", badge: "CFG", family: .keyValue,
            keywords: [], typeKeywords: []
        ),
        "dotenv": CodeLanguageDescriptor(
            id: "dotenv", displayName: "Environment", badge: "ENV", family: .keyValue,
            keywords: [], typeKeywords: []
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
        "strings": CodeLanguageDescriptor(
            id: "strings", displayName: "Localizable Strings", badge: "STRINGS", family: .cLike,
            keywords: [], typeKeywords: []
        ),
        "perl": CodeLanguageDescriptor(
            id: "perl", displayName: "Perl", badge: "PL", family: .scriptHash,
            keywords: [
                "my", "our", "local", "sub", "use", "require", "package", "if", "elsif", "else",
                "unless", "while", "until", "for", "foreach", "return", "next", "last", "redo",
                "given", "when", "default", "die", "warn", "print", "say"
            ],
            typeKeywords: []
        ),
        "php": CodeLanguageDescriptor(
            id: "php", displayName: "PHP", badge: "PHP", family: .cLike,
            keywords: [
                "abstract", "and", "array", "as", "break", "callable", "case", "catch", "class",
                "clone", "const", "continue", "declare", "default", "do", "echo", "else", "elseif",
                "empty", "enddeclare", "endfor", "endforeach", "endif", "endswitch", "endwhile",
                "enum", "eval", "exit", "extends", "final", "finally", "fn", "for", "foreach",
                "function", "global", "goto", "if", "implements", "include", "include_once",
                "instanceof", "insteadof", "interface", "isset", "list", "match", "namespace",
                "new", "or", "print", "private", "protected", "public", "readonly", "require",
                "require_once", "return", "static", "switch", "throw", "trait", "try", "unset",
                "use", "var", "while", "xor", "yield", "true", "false", "null"
            ],
            typeKeywords: ["int", "float", "bool", "string", "array", "object", "iterable", "mixed", "void", "never"]
        ),
        "lua": CodeLanguageDescriptor(
            id: "lua", displayName: "Lua", badge: "LUA", family: .cLike,
            keywords: [
                "and", "break", "do", "else", "elseif", "end", "false", "for", "function", "goto",
                "if", "in", "local", "nil", "not", "or", "repeat", "return", "then", "true",
                "until", "while"
            ],
            typeKeywords: ["self", "string", "table", "math", "io", "os"]
        ),
        "r": CodeLanguageDescriptor(
            id: "r", displayName: "R", badge: "R", family: .scriptHash,
            keywords: [
                "if", "else", "repeat", "while", "function", "for", "in", "next", "break",
                "TRUE", "FALSE", "NULL", "Inf", "NaN", "NA", "library", "require", "return"
            ],
            typeKeywords: ["numeric", "character", "logical", "list", "matrix", "factor"]
        ),
        "dart": CodeLanguageDescriptor(
            id: "dart", displayName: "Dart", badge: "DART", family: .cLike,
            keywords: [
                "abstract", "as", "assert", "async", "await", "base", "break", "case", "catch",
                "class", "const", "continue", "covariant", "default", "deferred", "do", "dynamic",
                "else", "enum", "export", "extends", "extension", "external", "factory", "false",
                "final", "finally", "for", "Function", "get", "hide", "if", "implements", "import",
                "in", "interface", "is", "late", "library", "mixin", "new", "null", "of", "on",
                "operator", "part", "required", "rethrow", "return", "sealed", "set", "show",
                "static", "super", "switch", "sync", "this", "throw", "true", "try", "typedef",
                "var", "void", "when", "while", "with", "yield"
            ],
            typeKeywords: ["int", "double", "num", "bool", "String", "List", "Map", "Set", "Future", "Stream", "Widget"]
        ),
        "scala": CodeLanguageDescriptor(
            id: "scala", displayName: "Scala", badge: "SCALA", family: .cLike,
            keywords: [
                "abstract", "case", "catch", "class", "def", "do", "else", "enum", "export",
                "extends", "false", "final", "finally", "for", "forSome", "given", "if", "implicit",
                "import", "lazy", "match", "new", "null", "object", "override", "package", "private",
                "protected", "return", "sealed", "super", "then", "this", "throw", "trait", "true",
                "try", "type", "using", "val", "var", "while", "with", "yield"
            ],
            typeKeywords: ["Int", "Long", "Double", "Float", "Boolean", "String", "Unit", "Option", "Seq", "List", "Map"]
        ),
        "zig": CodeLanguageDescriptor(
            id: "zig", displayName: "Zig", badge: "ZIG", family: .cLike,
            keywords: [
                "addrspace", "align", "allowzero", "and", "anyframe", "anytype", "asm", "async",
                "await", "break", "callconv", "catch", "comptime", "const", "continue", "defer",
                "else", "enum", "errdefer", "error", "export", "extern", "false", "fn", "for",
                "if", "inline", "linksection", "noalias", "noinline", "nosuspend", "null", "opaque",
                "or", "orelse", "packed", "pub", "resume", "return", "struct", "suspend", "switch",
                "test", "threadlocal", "true", "try", "undefined", "union", "unreachable", "usingnamespace",
                "var", "volatile", "while"
            ],
            typeKeywords: ["u8", "u16", "u32", "u64", "usize", "i8", "i16", "i32", "i64", "isize", "f32", "f64", "bool", "void", "noreturn", "type", "anyerror"]
        ),
        "graphql": CodeLanguageDescriptor(
            id: "graphql", displayName: "GraphQL", badge: "GQL", family: .cLike,
            keywords: [
                "query", "mutation", "subscription", "fragment", "on", "type", "interface", "union",
                "enum", "input", "scalar", "schema", "extend", "implements", "directive", "repeatable",
                "true", "false", "null"
            ],
            typeKeywords: ["Int", "Float", "String", "Boolean", "ID"]
        ),
        "proto": CodeLanguageDescriptor(
            id: "proto", displayName: "Protocol Buffers", badge: "PROTO", family: .cLike,
            keywords: [
                "syntax", "edition", "import", "weak", "public", "package", "option", "message",
                "enum", "service", "rpc", "returns", "stream", "repeated", "optional", "required",
                "oneof", "map", "reserved", "extensions", "extend", "to", "max", "true", "false"
            ],
            typeKeywords: ["double", "float", "int32", "int64", "uint32", "uint64", "sint32", "sint64", "fixed32", "fixed64", "sfixed32", "sfixed64", "bool", "string", "bytes"]
        ),
        "cmake": CodeLanguageDescriptor(
            id: "cmake", displayName: "CMake", badge: "CMAKE", family: .scriptHash,
            keywords: [
                "cmake_minimum_required", "project", "add_executable", "add_library", "target_link_libraries",
                "target_include_directories", "target_compile_options", "find_package", "set", "option",
                "if", "elseif", "else", "endif", "foreach", "endforeach", "function", "endfunction",
                "macro", "endmacro", "include", "install", "message", "return", "ON", "OFF", "TRUE", "FALSE"
            ],
            typeKeywords: ["PUBLIC", "PRIVATE", "INTERFACE", "REQUIRED", "STATIC", "SHARED"]
        ),
        "vue": CodeLanguageDescriptor(
            id: "vue", displayName: "Vue SFC", badge: "VUE", family: .markup,
            keywords: [], typeKeywords: []
        ),
        "svelte": CodeLanguageDescriptor(
            id: "svelte", displayName: "Svelte", badge: "SVELTE", family: .markup,
            keywords: [], typeKeywords: []
        ),
        "astro": CodeLanguageDescriptor(
            id: "astro", displayName: "Astro", badge: "ASTRO", family: .markup,
            keywords: [], typeKeywords: []
        ),
        "prisma": CodeLanguageDescriptor(
            id: "prisma", displayName: "Prisma Schema", badge: "PRISMA", family: .cLike,
            keywords: ["datasource", "generator", "model", "enum", "type", "view", "true", "false", "null"],
            typeKeywords: ["String", "Boolean", "Int", "BigInt", "Float", "Decimal", "DateTime", "Json", "Bytes"]
        ),
        "nix": CodeLanguageDescriptor(
            id: "nix", displayName: "Nix", badge: "NIX", family: .cLike,
            keywords: ["let", "in", "with", "inherit", "rec", "if", "then", "else", "assert", "import", "or", "true", "false", "null"],
            typeKeywords: []
        ),
        "cue": CodeLanguageDescriptor(
            id: "cue", displayName: "CUE", badge: "CUE", family: .cLike,
            keywords: ["package", "import", "if", "for", "in", "let", "true", "false", "null"],
            typeKeywords: ["string", "bytes", "bool", "int", "float", "number"]
        ),
        "solidity": CodeLanguageDescriptor(
            id: "solidity", displayName: "Solidity", badge: "SOL", family: .cLike,
            keywords: [
                "pragma", "solidity", "import", "contract", "interface", "library", "abstract",
                "struct", "enum", "event", "error", "modifier", "function", "constructor", "fallback",
                "receive", "public", "private", "internal", "external", "pure", "view", "payable",
                "memory", "storage", "calldata", "returns", "return", "emit", "require", "revert",
                "if", "else", "for", "while", "mapping", "true", "false"
            ],
            typeKeywords: ["address", "bool", "string", "bytes", "bytes32", "uint", "uint256", "int256"]
        ),
        "thrift": CodeLanguageDescriptor(
            id: "thrift", displayName: "Thrift IDL", badge: "THRIFT", family: .cLike,
            keywords: ["include", "cpp_include", "namespace", "const", "typedef", "enum", "struct", "union", "exception", "service", "extends", "throws", "oneway", "required", "optional", "void"],
            typeKeywords: ["bool", "byte", "i8", "i16", "i32", "i64", "double", "string", "binary", "list", "set", "map"]
        ),
        "flatbuffers": CodeLanguageDescriptor(
            id: "flatbuffers", displayName: "FlatBuffers", badge: "FBS", family: .cLike,
            keywords: ["namespace", "include", "attribute", "table", "struct", "enum", "union", "root_type", "file_identifier", "file_extension", "rpc_service"],
            typeKeywords: ["bool", "byte", "ubyte", "short", "ushort", "int", "uint", "int32", "uint32", "int64", "uint64", "float", "double", "string"]
        ),
        "metal": CodeLanguageDescriptor(
            id: "metal", displayName: "Metal Shader", badge: "METAL", family: .cLike,
            keywords: [
                "kernel", "vertex", "fragment", "device", "constant", "thread", "threadgroup",
                "using", "namespace", "struct", "return", "if", "else", "for", "while", "const",
                "constexpr", "inline", "true", "false"
            ],
            typeKeywords: ["void", "bool", "int", "uint", "half", "float", "float2", "float3", "float4", "half4", "float4x4", "texture2d", "sampler"]
        ),
        "glsl": CodeLanguageDescriptor(
            id: "glsl", displayName: "GLSL Shader", badge: "GLSL", family: .cLike,
            keywords: [
                "uniform", "in", "out", "inout", "layout", "location", "binding", "const",
                "struct", "if", "else", "for", "while", "return", "discard", "precision",
                "highp", "mediump", "lowp", "true", "false"
            ],
            typeKeywords: ["void", "bool", "int", "uint", "float", "vec2", "vec3", "vec4", "mat3", "mat4", "sampler2D"]
        ),
        "hlsl": CodeLanguageDescriptor(
            id: "hlsl", displayName: "HLSL Shader", badge: "HLSL", family: .cLike,
            keywords: [
                "cbuffer", "tbuffer", "struct", "register", "packoffset", "uniform", "in", "out",
                "inout", "const", "static", "if", "else", "for", "while", "return", "discard",
                "true", "false"
            ],
            typeKeywords: ["void", "bool", "int", "uint", "half", "float", "float2", "float3", "float4", "float4x4", "Texture2D", "SamplerState"]
        ),
        "wgsl": CodeLanguageDescriptor(
            id: "wgsl", displayName: "WGSL Shader", badge: "WGSL", family: .cLike,
            keywords: [
                "fn", "let", "var", "const", "override", "struct", "alias", "if", "else", "for",
                "while", "loop", "break", "continue", "return", "switch", "case", "default",
                "discard", "true", "false"
            ],
            typeKeywords: ["bool", "i32", "u32", "f32", "f16", "vec2", "vec3", "vec4", "mat4x4", "texture_2d", "sampler"]
        ),
        "elixir": CodeLanguageDescriptor(
            id: "elixir", displayName: "Elixir", badge: "EX", family: .scriptHash,
            keywords: [
                "def", "defp", "defmodule", "defstruct", "defprotocol", "defimpl", "defmacro",
                "do", "end", "fn", "case", "cond", "with", "if", "else", "unless", "when",
                "receive", "after", "try", "rescue", "catch", "raise", "alias", "import", "require",
                "use", "true", "false", "nil", "and", "or", "not", "in"
            ],
            typeKeywords: []
        ),
        "erlang": CodeLanguageDescriptor(
            id: "erlang", displayName: "Erlang", badge: "ERL", family: .cLike,
            keywords: [
                "after", "and", "andalso", "band", "begin", "bnot", "bor", "bsl", "bsr", "bxor",
                "case", "catch", "cond", "div", "end", "fun", "if", "let", "not", "of", "or",
                "orelse", "receive", "rem", "try", "when", "true", "false"
            ],
            typeKeywords: []
        ),
        "haskell": CodeLanguageDescriptor(
            id: "haskell", displayName: "Haskell", badge: "HS", family: .cLike,
            keywords: [
                "case", "class", "data", "default", "deriving", "do", "else", "forall", "if",
                "import", "in", "infix", "infixl", "infixr", "instance", "let", "module",
                "newtype", "of", "qualified", "then", "type", "where"
            ],
            typeKeywords: ["Int", "Integer", "Float", "Double", "Bool", "Char", "String", "Maybe", "Either", "IO"]
        ),
        "ocaml": CodeLanguageDescriptor(
            id: "ocaml", displayName: "OCaml", badge: "ML", family: .cLike,
            keywords: [
                "and", "as", "assert", "begin", "class", "constraint", "do", "done", "downto",
                "else", "end", "exception", "external", "false", "for", "fun", "function", "functor",
                "if", "in", "include", "inherit", "initializer", "lazy", "let", "match", "method",
                "module", "mutable", "new", "nonrec", "object", "of", "open", "or", "private",
                "rec", "sig", "struct", "then", "to", "true", "try", "type", "val", "virtual",
                "when", "while", "with"
            ],
            typeKeywords: ["int", "float", "bool", "char", "string", "bytes", "unit", "list", "option", "result"]
        ),
        "clojure": CodeLanguageDescriptor(
            id: "clojure", displayName: "Clojure", badge: "CLJ", family: .cLike,
            keywords: [
                "def", "defn", "defmacro", "defmulti", "defmethod", "defprotocol", "defrecord",
                "deftype", "ns", "require", "import", "let", "fn", "if", "when", "cond", "case",
                "loop", "recur", "do", "try", "catch", "finally", "throw", "true", "false", "nil"
            ],
            typeKeywords: []
        ),
        "groovy": CodeLanguageDescriptor(
            id: "groovy", displayName: "Groovy", badge: "GROOVY", family: .cLike,
            keywords: [
                "abstract", "as", "assert", "break", "case", "catch", "class", "const", "continue",
                "def", "default", "do", "else", "enum", "extends", "false", "final", "finally",
                "for", "if", "implements", "import", "in", "instanceof", "interface", "new", "null",
                "package", "private", "protected", "public", "return", "static", "super", "switch",
                "this", "throw", "throws", "trait", "true", "try", "var", "void", "while"
            ],
            typeKeywords: cLikeTypes
        ),
        "gradle": CodeLanguageDescriptor(
            id: "gradle", displayName: "Gradle", badge: "GRADLE", family: .cLike,
            keywords: [
                "plugins", "repositories", "dependencies", "implementation", "api", "testImplementation",
                "compileOnly", "runtimeOnly", "android", "tasks", "group", "version", "id", "apply",
                "subprojects", "allprojects", "def", "val", "var", "if", "else", "true", "false"
            ],
            typeKeywords: cLikeTypes
        ),
        "batch": CodeLanguageDescriptor(
            id: "batch", displayName: "Batch Script", badge: "BAT", family: .batch,
            keywords: ["echo", "set", "if", "else", "for", "in", "do", "call", "goto", "exit"],
            typeKeywords: []
        ),
        "vim": CodeLanguageDescriptor(
            id: "vim", displayName: "Vim Script", badge: "VIM", family: .scriptHash,
            keywords: ["set", "let", "if", "elseif", "else", "endif", "for", "endfor", "while", "endwhile", "function", "endfunction", "return", "call", "autocmd", "nnoremap", "inoremap", "vnoremap"],
            typeKeywords: []
        ),
        "jq": CodeLanguageDescriptor(
            id: "jq", displayName: "jq Filter", badge: "JQ", family: .scriptHash,
            keywords: ["def", "as", "if", "then", "elif", "else", "end", "and", "or", "not", "try", "catch", "reduce", "foreach", "import", "include", "true", "false", "null"],
            typeKeywords: ["map", "select", "keys", "values", "length", "empty"]
        ),
        "awk": CodeLanguageDescriptor(
            id: "awk", displayName: "AWK", badge: "AWK", family: .scriptHash,
            keywords: ["BEGIN", "END", "function", "if", "else", "for", "in", "while", "do", "break", "continue", "next", "exit", "return", "print", "printf", "delete"],
            typeKeywords: []
        ),
        "wat": CodeLanguageDescriptor(
            id: "wat", displayName: "WebAssembly Text", badge: "WAT", family: .cLike,
            keywords: ["module", "func", "param", "result", "local", "global", "memory", "table", "import", "export", "type", "data", "elem", "start", "call", "block", "loop", "if", "else", "end", "return"],
            typeKeywords: ["i32", "i64", "f32", "f64", "v128", "funcref", "externref"]
        ),
        "latex": CodeLanguageDescriptor(
            id: "latex", displayName: "LaTeX", badge: "TEX", family: .latex,
            keywords: [], typeKeywords: []
        ),
        "bibtex": CodeLanguageDescriptor(
            id: "bibtex", displayName: "BibTeX", badge: "BIB", family: .latex,
            keywords: [], typeKeywords: []
        ),
        "rst": CodeLanguageDescriptor(
            id: "rst", displayName: "reStructuredText", badge: "RST", family: .plain,
            keywords: [], typeKeywords: []
        ),
        "asciidoc": CodeLanguageDescriptor(
            id: "asciidoc", displayName: "AsciiDoc", badge: "ADOC", family: .plain,
            keywords: [], typeKeywords: []
        ),
        "org": CodeLanguageDescriptor(
            id: "org", displayName: "Org Mode", badge: "ORG", family: .scriptHash,
            keywords: [], typeKeywords: []
        ),
        "typst": CodeLanguageDescriptor(
            id: "typst", displayName: "Typst", badge: "TYPST", family: .cLike,
            keywords: ["let", "set", "show", "import", "include", "if", "else", "for", "in", "while", "break", "continue", "return", "true", "false", "none", "auto"],
            typeKeywords: []
        ),
        "http": CodeLanguageDescriptor(
            id: "http", displayName: "HTTP Request", badge: "HTTP", family: .http,
            keywords: [], typeKeywords: []
        ),
        "srt": CodeLanguageDescriptor(
            id: "srt", displayName: "SubRip Subtitle", badge: "SRT", family: .subtitle,
            keywords: [], typeKeywords: []
        ),
        "vtt": CodeLanguageDescriptor(
            id: "vtt", displayName: "WebVTT Subtitle", badge: "VTT", family: .subtitle,
            keywords: [], typeKeywords: []
        ),
        "ass": CodeLanguageDescriptor(
            id: "ass", displayName: "ASS / SSA Subtitle", badge: "ASS", family: .subtitle,
            keywords: [], typeKeywords: []
        ),
        "lrc": CodeLanguageDescriptor(
            id: "lrc", displayName: "LRC Lyrics", badge: "LRC", family: .subtitle,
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
