//
//  CSVParser.swift
//  DataQuickLook
//
//  RFC 4180-style delimited table parser for TSV, TAB, PSV, and DSV files.
//

import Foundation
import PreviewCore

struct CSVTable: Equatable, Sendable {
    let headers: [String]
    let rows: [[String]]
    let columnCount: Int
    let rowsTruncated: Bool
    let columnsTruncated: Bool

    var isTruncated: Bool {
        rowsTruncated || columnsTruncated
    }

    init(
        headers: [String],
        rows: [[String]],
        columnCount: Int,
        rowsTruncated: Bool = false,
        columnsTruncated: Bool = false
    ) {
        self.headers = headers
        self.rows = rows
        self.columnCount = columnCount
        self.rowsTruncated = rowsTruncated
        self.columnsTruncated = columnsTruncated
    }
}

enum CSVParser {
    static func detectDelimiter(in text: String) -> Character {
        let candidates: [Character] = ["|", ";", "\t", ","]
        var counts: [Character: Int] = [:]
        var inQuotes = false
        var sawNonEmptyContent = false
        var pendingTabs = 0

        let scalars = text.unicodeScalars
        var i = scalars.startIndex
        let end = scalars.endIndex

        while i < end {
            let scalar = scalars[i]
            if inQuotes {
                if scalar == "\"" {
                    let next = scalars.index(after: i)
                    if next < end && scalars[next] == "\"" {
                        i = scalars.index(after: next)
                        continue
                    }
                    inQuotes = false
                }
                i = scalars.index(after: i)
                continue
            }

            if scalar == "\"" {
                inQuotes = true
                if !sawNonEmptyContent && pendingTabs > 0 {
                    counts["\t", default: 0] += pendingTabs
                    pendingTabs = 0
                }
                sawNonEmptyContent = true
                i = scalars.index(after: i)
                continue
            }

            if scalar == "\n" || scalar == "\r" {
                if sawNonEmptyContent {
                    break
                }
                pendingTabs = 0
                i = scalars.index(after: i)
                continue
            }

            if scalar == "\t" && !sawNonEmptyContent {
                pendingTabs += 1
                i = scalars.index(after: i)
                continue
            }

            if scalar != " " && scalar != "\t" {
                if !sawNonEmptyContent && pendingTabs > 0 {
                    counts["\t", default: 0] += pendingTabs
                    pendingTabs = 0
                }
                sawNonEmptyContent = true
            }

            let ch = Character(scalar)
            if candidates.contains(ch) {
                counts[ch, default: 0] += 1
            }
            i = scalars.index(after: i)
        }

        if let best = candidates.max(by: { (counts[$0] ?? 0) < (counts[$1] ?? 0) }),
           (counts[best] ?? 0) > 0 {
            return best
        }
        return ","
    }

    static func parse(
        text: String,
        delimiter: Character = ",",
        firstRowIsHeader: Bool = true,
        maxRows: Int = 1_000,
        maxColumns: Int = 512
    ) -> CSVTable {
        guard !text.isEmpty else {
            return CSVTable(headers: [], rows: [], columnCount: 0)
        }

        let colCap = max(1, maxColumns)
        var parsedRows: [[String]] = []
        var currentRow: [String] = []
        var currentField = ""
        var currentFieldWasQuoted = false
        var rowHasQuotedField = false
        var inQuotes = false
        var reachedRowLimit = false
        var columnLimitExceeded = false

        let scalars = text.unicodeScalars
        let end = scalars.endIndex
        let delimScalar = delimiter.unicodeScalars.first!
        var i = scalars.startIndex

        func finishField() {
            if currentRow.count < colCap {
                currentRow.append(currentField)
            } else {
                columnLimitExceeded = true
            }
            if currentFieldWasQuoted {
                rowHasQuotedField = true
            }
            currentField = ""
            currentFieldWasQuoted = false
        }

        func finishRow() -> Bool {
            finishField()
            // Ignore a lone unquoted trailing empty line at EOF
            if currentRow.count == 1 && currentRow[0].isEmpty && !rowHasQuotedField && i >= end {
                currentRow = []
                rowHasQuotedField = false
                return true
            }
            parsedRows.append(currentRow)
            currentRow = []
            rowHasQuotedField = false
            let limit = firstRowIsHeader ? maxRows + 1 : maxRows
            if parsedRows.count >= limit {
                reachedRowLimit = true
                return false
            }
            return true
        }

        while i < end {
            let scalar = scalars[i]
            if inQuotes {
                if scalar == "\"" {
                    let next = scalars.index(after: i)
                    if next < end && scalars[next] == "\"" {
                        currentField.append("\"")
                        i = scalars.index(after: next)
                        continue
                    } else {
                        inQuotes = false
                    }
                } else {
                    currentField.unicodeScalars.append(scalar)
                }
                i = scalars.index(after: i)
                continue
            }

            if scalar == "\"" && currentField.isEmpty {
                inQuotes = true
                currentFieldWasQuoted = true
                i = scalars.index(after: i)
                continue
            }

            if scalar == delimScalar {
                finishField()
                i = scalars.index(after: i)
                continue
            }

            if scalar == "\r" {
                let next = scalars.index(after: i)
                if next < end && scalars[next] == "\n" {
                    i = scalars.index(after: next)
                } else {
                    i = next
                }
                if !finishRow() { break }
                continue
            }

            if scalar == "\n" {
                i = scalars.index(after: i)
                if !finishRow() { break }
                continue
            }

            currentField.unicodeScalars.append(scalar)
            i = scalars.index(after: i)
        }

        if !reachedRowLimit && (!currentField.isEmpty || !currentRow.isEmpty || currentFieldWasQuoted) {
            _ = finishRow()
        }

        var rowsTruncated = false
        if reachedRowLimit {
            var tail = i
            while tail < end, scalars[tail] == "\r" || scalars[tail] == "\n" {
                tail = scalars.index(after: tail)
            }
            if tail < end {
                rowsTruncated = true
            }
        }

        guard !parsedRows.isEmpty else {
            return CSVTable(headers: [], rows: [], columnCount: 0)
        }

        let rawColumnCount = min(colCap, parsedRows.map(\.count).max() ?? 0)
        let headers: [String]
        let dataRows: [[String]]
        let colFormat = PreviewPreferencesStore.localizedCore("Column %d", comment: "Fallback CSV column header")

        if firstRowIsHeader {
            var first = parsedRows[0]
            while first.count < rawColumnCount {
                first.append(String.localizedStringWithFormat(colFormat, first.count + 1))
            }
            headers = first.enumerated().map { idx, title in
                let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
                return trimmed.isEmpty ? String.localizedStringWithFormat(colFormat, idx + 1) : title
            }
            dataRows = Array(parsedRows.dropFirst())
        } else {
            headers = (0..<rawColumnCount).map { String.localizedStringWithFormat(colFormat, $0 + 1) }
            dataRows = parsedRows
        }

        let normalizedRows = dataRows.map { row -> [String] in
            if row.count == rawColumnCount { return row }
            var padded = row
            padded.append(contentsOf: repeatElement("", count: max(0, rawColumnCount - row.count)))
            return padded
        }

        return CSVTable(
            headers: headers,
            rows: normalizedRows,
            columnCount: rawColumnCount,
            rowsTruncated: rowsTruncated,
            columnsTruncated: columnLimitExceeded
        )
    }
}
