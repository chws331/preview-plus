//
//  StructuredDataNode.swift
//  DataQuickLook
//

import Foundation

enum StructuredValueKind: String, Equatable, Sendable {
    case object
    case array
    case string
    case number
    case boolean
    case null
    case date
    case data

    var badgeLabel: String {
        switch self {
        case .object: return "Object"
        case .array: return "Array"
        case .string: return "String"
        case .number: return "Number"
        case .boolean: return "Boolean"
        case .null: return "Null"
        case .date: return "Date"
        case .data: return "Data"
        }
    }
}

enum StructuredDataError: LocalizedError, Equatable, Sendable {
    case invalidJSON
    case invalidPropertyList

    var errorDescription: String? {
        switch self {
        case .invalidJSON:
            return NSLocalizedString("Unable to parse JSON structure.", comment: "Invalid JSON")
        case .invalidPropertyList:
            return NSLocalizedString("Unable to parse Property List.", comment: "Invalid plist")
        }
    }
}

final class StructuredDataNode: @unchecked Sendable {
    let key: String
    let keyPath: String
    let kind: StructuredValueKind
    let displayValue: String
    let rawCopyString: String
    let childCount: Int

    private let rawContainer: Any?
    private var materializedChildren: [StructuredDataNode]?

    var isExpandable: Bool {
        childCount > 0
    }

    var children: [StructuredDataNode] {
        if let existing = materializedChildren {
            return existing
        }
        let built = Self.buildChildren(from: rawContainer, parentPath: keyPath)
        materializedChildren = built
        return built
    }

    init(key: String, keyPath: String, value: Any) {
        self.key = key
        self.keyPath = keyPath

        if let dict = value as? [String: Any] {
            self.kind = .object
            self.childCount = dict.count
            self.displayValue = "{ \(dict.count) \(dict.count == 1 ? "key" : "keys") }"
            self.rawContainer = dict
            self.rawCopyString = Self.jsonSnippet(from: dict) ?? self.displayValue
        } else if let array = value as? [Any] {
            self.kind = .array
            self.childCount = array.count
            self.displayValue = "[ \(array.count) \(array.count == 1 ? "item" : "items") ]"
            self.rawContainer = array
            self.rawCopyString = Self.jsonSnippet(from: array) ?? self.displayValue
        } else if value is NSNull {
            self.kind = .null
            self.childCount = 0
            self.displayValue = "null"
            self.rawContainer = nil
            self.rawCopyString = "null"
        } else if let bool = Self.extractBoolean(value) {
            self.kind = .boolean
            self.childCount = 0
            self.displayValue = bool ? "true" : "false"
            self.rawContainer = nil
            self.rawCopyString = self.displayValue
        } else if let number = value as? NSNumber {
            self.kind = .number
            self.childCount = 0
            self.displayValue = number.stringValue
            self.rawContainer = nil
            self.rawCopyString = number.stringValue
        } else if let str = value as? String {
            self.kind = .string
            self.childCount = 0
            self.displayValue = "\"\(str)\""
            self.rawContainer = nil
            self.rawCopyString = str
        } else if let date = value as? Date {
            self.kind = .date
            self.childCount = 0
            let formatted = ISO8601DateFormatter().string(from: date)
            self.displayValue = formatted
            self.rawContainer = nil
            self.rawCopyString = formatted
        } else if let data = value as? Data {
            self.kind = .data
            self.childCount = 0
            self.displayValue = "<\(data.count) bytes>"
            self.rawContainer = nil
            self.rawCopyString = data.base64EncodedString()
        } else {
            self.kind = .string
            self.childCount = 0
            self.displayValue = String(describing: value)
            self.rawContainer = nil
            self.rawCopyString = self.displayValue
        }
    }

    private static func extractBoolean(_ value: Any) -> Bool? {
        guard let number = value as? NSNumber else { return nil }
        if CFGetTypeID(number) == CFBooleanGetTypeID() {
            return number.boolValue
        }
        return nil
    }

    private static func buildChildren(from container: Any?, parentPath: String) -> [StructuredDataNode] {
        if let dict = container as? [String: Any] {
            return dict.keys.sorted { $0.localizedStandardCompare($1) == .orderedAscending }.compactMap { childKey in
                guard let childValue = dict[childKey] else { return nil }
                let childPath = Self.escapedObjectPath(parent: parentPath, key: childKey)
                return StructuredDataNode(key: childKey, keyPath: childPath, value: childValue)
            }
        }
        if let array = container as? [Any] {
            return array.enumerated().map { index, element in
                StructuredDataNode(key: "[\(index)]", keyPath: "\(parentPath)[\(index)]", value: element)
            }
        }
        return []
    }

    private static func escapedObjectPath(parent: String, key: String) -> String {
        let isSimple = key.allSatisfy { $0.isLetter || $0.isNumber || $0 == "_" }
        if isSimple, !key.isEmpty {
            return "\(parent).\(key)"
        }
        let escaped = key.replacingOccurrences(of: "\"", with: "\\\"")
        return "\(parent)[\"\(escaped)\"]"
    }

    private static func jsonSnippet(from object: Any) -> String? {
        guard JSONSerialization.isValidJSONObject(object),
              let data = try? JSONSerialization.data(withJSONObject: object, options: [.prettyPrinted, .sortedKeys]),
              let str = String(data: data, encoding: .utf8) else {
            return nil
        }
        return str
    }

    // MARK: - Parsers

    static func parseJSON(data: Data) throws -> StructuredDataNode {
        if let direct = try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed]) {
            return StructuredDataNode(key: "root", keyPath: "$", value: direct)
        }
        // Fallback for JSONC (strip // and /* */ comments + trailing commas outside strings)
        guard let text = String(data: data, encoding: .utf8) else {
            throw StructuredDataError.invalidJSON
        }
        let stripped = stripJSONCommentsAndTrailingCommas(text)
        guard let cleanData = stripped.data(using: .utf8),
              let parsed = try? JSONSerialization.jsonObject(with: cleanData, options: [.fragmentsAllowed]) else {
            throw StructuredDataError.invalidJSON
        }
        return StructuredDataNode(key: "root", keyPath: "$", value: parsed)
    }

    static func parseJSONLines(text: String, maxLines: Int = 1_000) throws -> StructuredDataNode {
        var items: [Any] = []
        for rawLine in text.split(whereSeparator: \.isNewline) {
            let trimmed = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }
            guard let lineData = trimmed.data(using: .utf8),
                  let parsed = try? JSONSerialization.jsonObject(with: lineData, options: [.fragmentsAllowed]) else {
                continue
            }
            items.append(parsed)
            if items.count >= maxLines {
                break
            }
        }
        guard !items.isEmpty else {
            throw StructuredDataError.invalidJSON
        }
        return StructuredDataNode(key: "root", keyPath: "$", value: items)
    }

    static func parsePropertyList(data: Data) throws -> StructuredDataNode {
        guard let plist = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil) else {
            throw StructuredDataError.invalidPropertyList
        }
        return StructuredDataNode(key: "root", keyPath: "$", value: plist)
    }

    static func stripJSONCommentsAndTrailingCommas(_ input: String) -> String {
        let chars = Array(input.unicodeScalars)
        let count = chars.count
        var output = String.UnicodeScalarView()
        var i = 0
        var inString = false

        while i < count {
            let c = chars[i]
            if inString {
                output.append(c)
                if c == "\\" && i + 1 < count {
                    i += 1
                    output.append(chars[i])
                } else if c == "\"" {
                    inString = false
                }
                i += 1
                continue
            }

            if c == "\"" {
                inString = true
                output.append(c)
                i += 1
                continue
            }

            if c == "/" && i + 1 < count && chars[i + 1] == "/" {
                i += 2
                while i < count && chars[i] != "\n" { i += 1 }
                continue
            }

            if c == "/" && i + 1 < count && chars[i + 1] == "*" {
                i += 2
                while i + 1 < count && !(chars[i] == "*" && chars[i + 1] == "/") { i += 1 }
                i = min(count, i + 2)
                continue
            }

            if c == "," {
                var j = i + 1
                while j < count && (chars[j] == " " || chars[j] == "\t" || chars[j] == "\n" || chars[j] == "\r") {
                    j += 1
                }
                if j < count && (chars[j] == "]" || chars[j] == "}") {
                    i += 1
                    continue
                }
            }

            output.append(c)
            i += 1
        }
        return String(output)
    }
}
