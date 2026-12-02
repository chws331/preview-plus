//
//  CSVParser.swift
//  DataQuickLook
//

import Foundation

struct CSVTable: Equatable, Sendable {
    let headers: [String]
    let rows: [[String]]
    let columnCount: Int
    let isTruncated: Bool
}

enum CSVParser {
    static func parse(
        text: String,
        delimiter: Character = ",",
        firstRowIsHeader: Bool = true,
        maxRows: Int = 1_000,
        maxColumns: Int = 512
    ) -> CSVTable {
        guard !text.isEmpty else {
            return CSVTable(headers: [], rows: [], columnCount: 0, isTruncated: false)
        }

        let colCap = max(1, maxColumns)
        var parsedRows: [[String]] = []
        var currentRow: [String] = []
        var currentField = ""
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
            currentField = ""
        }

        func finishRow() -> Bool {
            finishField()
            // Ignore a lone trailing empty line at EOF
            if currentRow.count == 1 && currentRow[0].isEmpty && i >= end {
                currentRow = []
                return true
            }
            parsedRows.append(currentRow)
            currentRow = []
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

        if !reachedRowLimit && (!currentField.isEmpty || !currentRow.isEmpty) {
            _ = finishRow()
        }

        var isTruncated = columnLimitExceeded
        if reachedRowLimit {
            var tail = i
            while tail < end, scalars[tail] == "\r" || scalars[tail] == "\n" {
                tail = scalars.index(after: tail)
            }
            if tail < end {
                isTruncated = true
            }
        }

        guard !parsedRows.isEmpty else {
            return CSVTable(headers: [], rows: [], columnCount: 0, isTruncated: false)
        }

        let rawColumnCount = min(colCap, parsedRows.map(\.count).max() ?? 0)
        let headers: [String]
        let dataRows: [[String]]

        if firstRowIsHeader {
            var first = parsedRows[0]
            while first.count < rawColumnCount {
                first.append("Column \(first.count + 1)")
            }
            headers = first.enumerated().map { idx, title in
                let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
                return trimmed.isEmpty ? "Column \(idx + 1)" : title
            }
            dataRows = Array(parsedRows.dropFirst())
        } else {
            headers = (0..<rawColumnCount).map { "Column \($0 + 1)" }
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
            isTruncated: isTruncated
        )
    }
}
