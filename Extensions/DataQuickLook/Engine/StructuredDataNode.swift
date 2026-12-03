//
//  StructuredDataNode.swift
//  DataQuickLook
//
//  Tree model and parsers for JSON, JSON5, JSONC, JSONL, Property Lists, and Provisioning Profiles.
//

import Foundation
import PreviewCore
import Security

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
            return PreviewPreferencesStore.localizedCore("Unable to parse JSON structure.", comment: "Invalid JSON")
        case .invalidPropertyList:
            return PreviewPreferencesStore.localizedCore("Unable to parse Property List.", comment: "Invalid plist")
        }
    }
}

final class StructuredDataNode: @unchecked Sendable {
    let key: String
    let keyPath: String
    let kind: StructuredValueKind
    let displayValue: String
    let childCount: Int

    private let rawContainer: Any?
    private let rawLeafData: Data?
    private let staticCopyString: String?
    private var materializedChildren: [StructuredDataNode]?

    var rawCopyString: String {
        if let staticCopyString {
            return staticCopyString
        }
        if let rawLeafData {
            return rawLeafData.base64EncodedString()
        }
        if let rawContainer, let snippet = Self.jsonSnippet(from: rawContainer) {
            return snippet
        }
        return displayValue
    }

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

    func prewarm(depth: Int, maxNodes: Int) {
        guard depth > 0, maxNodes > 0, isExpandable else { return }
        var queue: [(node: StructuredDataNode, level: Int)] = [(self, 0)]
        var index = 0
        var remainingBudget = maxNodes
        while index < queue.count, remainingBudget > 0 {
            let (node, level) = queue[index]
            index += 1
            guard level < depth, node.isExpandable else { continue }
            let loadedChildren = node.children
            for child in loadedChildren where child.isExpandable {
                remainingBudget -= 1
                if level + 1 < depth && remainingBudget > 0 {
                    queue.append((child, level + 1))
                }
                if remainingBudget <= 0 { break }
            }
        }
    }

    init(key: String, keyPath: String, value: Any) {
        self.key = key
        self.keyPath = keyPath

        if let dict = value as? [String: Any] {
            self.kind = .object
            self.childCount = dict.count
            self.displayValue = String.localizedStringWithFormat(
                PreviewPreferencesStore.localizedCore("{ %d keys }", comment: "JSON object summary"),
                dict.count
            )
            self.rawContainer = dict
            self.rawLeafData = nil
            self.staticCopyString = nil
        } else if let array = value as? [Any] {
            self.kind = .array
            self.childCount = array.count
            self.displayValue = String.localizedStringWithFormat(
                PreviewPreferencesStore.localizedCore("[ %d items ]", comment: "JSON array summary"),
                array.count
            )
            self.rawContainer = array
            self.rawLeafData = nil
            self.staticCopyString = nil
        } else if value is NSNull {
            self.kind = .null
            self.childCount = 0
            self.displayValue = "null"
            self.rawContainer = nil
            self.rawLeafData = nil
            self.staticCopyString = "null"
        } else if let bool = Self.extractBoolean(value) {
            self.kind = .boolean
            self.childCount = 0
            let text = bool ? "true" : "false"
            self.displayValue = text
            self.rawContainer = nil
            self.rawLeafData = nil
            self.staticCopyString = text
        } else if let number = value as? NSNumber {
            self.kind = .number
            self.childCount = 0
            self.displayValue = number.stringValue
            self.rawContainer = nil
            self.rawLeafData = nil
            self.staticCopyString = number.stringValue
        } else if let str = value as? String {
            self.kind = .string
            self.childCount = 0
            self.displayValue = "\"\(str)\""
            self.rawContainer = nil
            self.rawLeafData = nil
            self.staticCopyString = str
        } else if let date = value as? Date {
            self.kind = .date
            self.childCount = 0
            let formatted = date.ISO8601Format()
            self.displayValue = formatted
            self.rawContainer = nil
            self.rawLeafData = nil
            self.staticCopyString = formatted
        } else if let data = value as? Data {
            self.kind = .data
            self.childCount = 0
            self.displayValue = String.localizedStringWithFormat(
                PreviewPreferencesStore.localizedCore("<%d bytes>", comment: "Binary data summary"),
                data.count
            )
            self.rawContainer = nil
            self.rawLeafData = data
            self.staticCopyString = nil
        } else {
            self.kind = .string
            self.childCount = 0
            let text = String(describing: value)
            self.displayValue = text
            self.rawContainer = nil
            self.rawLeafData = nil
            self.staticCopyString = text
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
        let isSimple = !key.isEmpty
            && !(key.first?.isNumber ?? false)
            && key.allSatisfy { $0.isLetter || $0.isNumber || $0 == "_" }
        if isSimple {
            return "\(parent).\(key)"
        }
        let escaped = key
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
        return "\(parent)[\"\(escaped)\"]"
    }

    private static func jsonSerializableValue(_ value: Any) -> Any {
        if let dict = value as? [String: Any] {
            return dict.mapValues(jsonSerializableValue)
        }
        if let array = value as? [Any] {
            return array.map(jsonSerializableValue)
        }
        if let date = value as? Date {
            return date.ISO8601Format()
        }
        if let data = value as? Data {
            return data.prefix(65_536).base64EncodedString()
        }
        return value
    }

    private static func jsonSnippet(from object: Any) -> String? {
        let normalized = jsonSerializableValue(object)
        guard JSONSerialization.isValidJSONObject(normalized),
              let data = try? JSONSerialization.data(withJSONObject: normalized, options: [.prettyPrinted, .sortedKeys]),
              let str = String(data: data, encoding: .utf8) else {
            return nil
        }
        return str
    }

    // MARK: - Parsers

    static func parseJSON(data: Data) throws -> StructuredDataNode {
        let payload = data.starts(with: [0xEF, 0xBB, 0xBF]) ? Data(data.dropFirst(3)) : data
        if let direct = try? JSONSerialization.jsonObject(with: payload, options: [.fragmentsAllowed, .json5Allowed]) {
            return StructuredDataNode(key: "root", keyPath: "$", value: direct)
        }
        // Fallback for JSONC / UTF-16 JSON with comments + trailing commas
        let text = BoundedFileReader.decodeUTF8Prefix(from: data, isTruncated: false)
        guard !text.isEmpty else {
            throw StructuredDataError.invalidJSON
        }
        let stripped = stripJSONCommentsAndTrailingCommas(text)
        guard let cleanData = stripped.data(using: .utf8),
              let parsed = try? JSONSerialization.jsonObject(with: cleanData, options: [.fragmentsAllowed, .json5Allowed]) else {
            throw StructuredDataError.invalidJSON
        }
        return StructuredDataNode(key: "root", keyPath: "$", value: parsed)
    }

    static func parseJSONLines(text: String, maxLines: Int = 1_000) throws -> (root: StructuredDataNode, isTruncated: Bool) {
        var items: [Any] = []
        var isTruncated = false
        for rawLine in text.split(whereSeparator: \.isNewline) {
            let trimmed = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }
            guard let lineData = trimmed.data(using: .utf8),
                  let parsed = try? JSONSerialization.jsonObject(with: lineData, options: [.fragmentsAllowed]) else {
                continue
            }
            if items.count >= maxLines {
                isTruncated = true
                break
            }
            items.append(parsed)
        }
        guard !items.isEmpty else {
            throw StructuredDataError.invalidJSON
        }
        return (StructuredDataNode(key: "root", keyPath: "$", value: items), isTruncated)
    }

    static func parsePropertyList(data: Data) throws -> StructuredDataNode {
        guard let plist = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil) else {
            throw StructuredDataError.invalidPropertyList
        }
        return StructuredDataNode(key: "root", keyPath: "$", value: plist)
    }

    private static func decodeCMSPayload(from data: Data) -> Data? {
        var decoder: CMSDecoder?
        guard CMSDecoderCreate(&decoder) == errSecSuccess, let decoder else {
            return nil
        }
        let updateStatus = data.withUnsafeBytes { rawBuffer -> OSStatus in
            guard let baseAddress = rawBuffer.baseAddress, rawBuffer.count > 0 else {
                return errSecParam
            }
            return CMSDecoderUpdateMessage(decoder, baseAddress, rawBuffer.count)
        }
        guard updateStatus == errSecSuccess,
              CMSDecoderFinalizeMessage(decoder) == errSecSuccess else {
            return nil
        }
        var content: CFData?
        guard CMSDecoderCopyContent(decoder, &content) == errSecSuccess,
              let content else {
            return nil
        }
        return content as Data
    }

    static func parseProvisioningProfile(data: Data) throws -> StructuredDataNode {
        if let cmsPayload = decodeCMSPayload(from: data),
           let plist = try? PropertyListSerialization.propertyList(from: cmsPayload, options: [], format: nil) {
            return StructuredDataNode(key: "root", keyPath: "$", value: plist)
        }

        if let direct = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil) {
            return StructuredDataNode(key: "root", keyPath: "$", value: direct)
        }

        let xmlHeader = Data("<?xml".utf8)
        let plistOpen = Data("<plist".utf8)
        let plistClose = Data("</plist>".utf8)

        let startRange = data.range(of: xmlHeader) ?? data.range(of: plistOpen)
        guard let start = startRange?.lowerBound,
              let endRange = data.range(of: plistClose, options: [], in: start..<data.endIndex) else {
            throw StructuredDataError.invalidPropertyList
        }

        let plistData = Data(data[start..<endRange.upperBound])
        guard let plist = try? PropertyListSerialization.propertyList(from: plistData, options: [], format: nil) else {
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
                while i < count && chars[i] != "\n" && chars[i] != "\r" { i += 1 }
                continue
            }

            if c == "/" && i + 1 < count && chars[i + 1] == "*" {
                i += 2
                while i + 1 < count && !(chars[i] == "*" && chars[i + 1] == "/") { i += 1 }
                i = min(count, i + 2)
                output.append(" ")
                continue
            }

            if c == "," {
                var j = i + 1
                while j < count {
                    let next = chars[j]
                    if next == " " || next == "\t" || next == "\n" || next == "\r" {
                        j += 1
                    } else if next == "/" && j + 1 < count && chars[j + 1] == "/" {
                        j += 2
                        while j < count && chars[j] != "\n" && chars[j] != "\r" { j += 1 }
                    } else if next == "/" && j + 1 < count && chars[j + 1] == "*" {
                        j += 2
                        while j + 1 < count && !(chars[j] == "*" && chars[j + 1] == "/") { j += 1 }
                        j = min(count, j + 2)
                    } else {
                        break
                    }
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
