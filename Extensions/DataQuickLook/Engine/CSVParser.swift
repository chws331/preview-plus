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
        maxRows: Int = 1_000
    ) -> CSVTable {
        guard !text.isEmpty else {
            return CSVTable(headers: [], rows: [], columnCount: 0, isTruncated: false)
        }

        var parsedRows: [[String]] = []
        var currentRow: [String] = []
        var currentField = ""
        var inQuotes = false
        var isTruncated = false

        let scalars = Array(text.unicodeScalars)
        let delimScalar = delimiter.unicodeScalars.first!
        var i = 0
        let count = scalars.count

        func finishField() {
            currentRow.append(currentField)
            currentField = ""
        }

        func finishRow() -> Bool {
            finishField()
            // Ignore a lone trailing empty line at EOF
            if currentRow.count == 1 && currentRow[0].isEmpty && i >= count {
                currentRow = []
                return true
            }
            parsedRows.append(currentRow)
            currentRow = []
            let limit = firstRowIsHeader ? maxRows + 1 : maxRows
            if parsedRows.count >= limit {
                isTruncated = true
                return false
            }
            return true
        }

        while i < count {
            let scalar = scalars[i]
            if inQuotes {
                if scalar == "\"" {
                    if i + 1 < count && scalars[i + 1] == "\"" {
                        currentField.append("\"")
                        i += 2
                        continue
                    } else {
                        inQuotes = false
                    }
                } else {
                    currentField.unicodeScalars.append(scalar)
                }
                i += 1
                continue
            }

            if scalar == "\"" && currentField.isEmpty {
                inQuotes = true
                i += 1
                continue
            }

            if scalar == delimScalar {
                finishField()
                i += 1
                continue
            }

            if scalar == "\r" {
                if i + 1 < count && scalars[i + 1] == "\n" {
                    i += 2
                } else {
                    i += 1
                }
                if !finishRow() { break }
                continue
            }

            if scalar == "\n" {
                i += 1
                if !finishRow() { break }
                continue
            }

            currentField.unicodeScalars.append(scalar)
            i += 1
        }

        if !isTruncated && (!currentField.isEmpty || !currentRow.isEmpty) {
            _ = finishRow()
        }

        guard !parsedRows.isEmpty else {
            return CSVTable(headers: [], rows: [], columnCount: 0, isTruncated: false)
        }

        let rawColumnCount = parsedRows.map(\.count).max() ?? 0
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
