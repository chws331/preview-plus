//
//  SQLiteReader.swift
//  DataQuickLook
//
//  Read-only SQLite inspector using system libsqlite3 with cancellation support.
//

import Darwin
import Foundation
import os
import PreviewCore

enum SQLiteCellValue: Equatable, Sendable {
    case null
    case integer(Int64)
    case real(Double)
    case text(String)
    case blob(Int)

    var displayText: String {
        switch self {
        case .null: return "NULL"
        case .integer(let v): return String(v)
        case .real(let v): return String(v)
        case .text(let s): return s
        case .blob(let count):
            return String.localizedStringWithFormat(
                PreviewPreferencesStore.localizedCore("<BLOB %d bytes>", comment: "SQLite BLOB cell placeholder"),
                count
            )
        }
    }

    var isNull: Bool {
        if case .null = self { return true }
        return false
    }

    var isBlob: Bool {
        if case .blob = self { return true }
        return false
    }
}

struct SQLiteTableInfo: Equatable, Sendable {
    let name: String
    let kind: String
    let sql: String?
    let rowCount: Int?
}

struct SQLiteQueryResult: Equatable, Sendable {
    let columns: [String]
    let rows: [[SQLiteCellValue]]
    let isTruncated: Bool
}

enum SQLiteReaderError: LocalizedError, Equatable, Sendable {
    case libraryUnavailable
    case openFailed(String)
    case queryFailed(String)

    var errorDescription: String? {
        switch self {
        case .libraryUnavailable:
            return PreviewPreferencesStore.localizedCore("SQLite library is unavailable on this system.", comment: "SQLite load error")
        case .openFailed(let detail):
            return detail.isEmpty
                ? PreviewPreferencesStore.localizedCore("Unable to open SQLite database.", comment: "SQLite open error")
                : detail
        case .queryFailed(let detail):
            return detail.isEmpty
                ? PreviewPreferencesStore.localizedCore("Unable to query SQLite database.", comment: "SQLite query error")
                : detail
        }
    }
}

enum SQLiteReader {
    private static let sqliteOK: CInt = 0
    private static let sqliteBusy: CInt = 5
    private static let sqliteLocked: CInt = 6
    private static let sqliteReadonly: CInt = 8
    private static let sqliteInterruptCode: CInt = 9
    private static let sqliteIOErr: CInt = 10
    private static let sqliteCantOpen: CInt = 14
    private static let sqliteRow: CInt = 100
    private static let sqliteDone: CInt = 101

    private static let sqliteOpenReadonly: CInt = 0x0000_0001
    private static let sqliteOpenURI: CInt = 0x0000_0040
    private static let sqliteOpenFullMutex: CInt = 0x0001_0000

    private static let sqliteInteger: CInt = 1
    private static let sqliteFloat: CInt = 2
    private static let sqliteText: CInt = 3
    private static let sqliteBlob: CInt = 4
    private static let sqliteNull: CInt = 5

    private static let maxTextCellBytes = 32 * 1024
    private static let maxQuickRowCountTables = 50
    private static let maxQuickRowCountLimit = 10_000
    private static let maxTotalQuickRowCountBudget = 50_000

    private struct LibSQLiteSymbols: @unchecked Sendable {
        let openV2: @convention(c) (UnsafePointer<CChar>?, UnsafeMutablePointer<OpaquePointer?>?, CInt, UnsafePointer<CChar>?) -> CInt
        let closeV2: @convention(c) (OpaquePointer?) -> CInt
        let prepareV2: @convention(c) (OpaquePointer?, UnsafePointer<CChar>?, CInt, UnsafeMutablePointer<OpaquePointer?>?, UnsafeMutablePointer<UnsafePointer<CChar>?>?) -> CInt
        let step: @convention(c) (OpaquePointer?) -> CInt
        let finalize: @convention(c) (OpaquePointer?) -> CInt
        let columnCount: @convention(c) (OpaquePointer?) -> CInt
        let columnName: @convention(c) (OpaquePointer?, CInt) -> UnsafePointer<CChar>?
        let columnType: @convention(c) (OpaquePointer?, CInt) -> CInt
        let columnInt64: @convention(c) (OpaquePointer?, CInt) -> Int64
        let columnDouble: @convention(c) (OpaquePointer?, CInt) -> Double
        let columnText: @convention(c) (OpaquePointer?, CInt) -> UnsafePointer<UInt8>?
        let columnBytes: @convention(c) (OpaquePointer?, CInt) -> CInt
        let errmsg: @convention(c) (OpaquePointer?) -> UnsafePointer<CChar>?
        let errcode: (@convention(c) (OpaquePointer?) -> CInt)?
        let interrupt: (@convention(c) (OpaquePointer?) -> Void)?

        static func load() -> Self? {
            guard let handle = dlopen("/usr/lib/libsqlite3.dylib", RTLD_LAZY | RTLD_LOCAL) else {
                return nil
            }
            func sym<T>(_ name: String, as _: T.Type) -> T? {
                guard let ptr = dlsym(handle, name) else { return nil }
                return unsafeBitCast(ptr, to: T.self)
            }

            guard
                let openV2 = sym("sqlite3_open_v2", as: (@convention(c) (UnsafePointer<CChar>?, UnsafeMutablePointer<OpaquePointer?>?, CInt, UnsafePointer<CChar>?) -> CInt).self),
                let closeV2 = sym("sqlite3_close_v2", as: (@convention(c) (OpaquePointer?) -> CInt).self),
                let prepareV2 = sym("sqlite3_prepare_v2", as: (@convention(c) (OpaquePointer?, UnsafePointer<CChar>?, CInt, UnsafeMutablePointer<OpaquePointer?>?, UnsafeMutablePointer<UnsafePointer<CChar>?>?) -> CInt).self),
                let step = sym("sqlite3_step", as: (@convention(c) (OpaquePointer?) -> CInt).self),
                let finalize = sym("sqlite3_finalize", as: (@convention(c) (OpaquePointer?) -> CInt).self),
                let columnCount = sym("sqlite3_column_count", as: (@convention(c) (OpaquePointer?) -> CInt).self),
                let columnName = sym("sqlite3_column_name", as: (@convention(c) (OpaquePointer?, CInt) -> UnsafePointer<CChar>?).self),
                let columnType = sym("sqlite3_column_type", as: (@convention(c) (OpaquePointer?, CInt) -> CInt).self),
                let columnInt64 = sym("sqlite3_column_int64", as: (@convention(c) (OpaquePointer?, CInt) -> Int64).self),
                let columnDouble = sym("sqlite3_column_double", as: (@convention(c) (OpaquePointer?, CInt) -> Double).self),
                let columnText = sym("sqlite3_column_text", as: (@convention(c) (OpaquePointer?, CInt) -> UnsafePointer<UInt8>?).self),
                let columnBytes = sym("sqlite3_column_bytes", as: (@convention(c) (OpaquePointer?, CInt) -> CInt).self),
                let errmsg = sym("sqlite3_errmsg", as: (@convention(c) (OpaquePointer?) -> UnsafePointer<CChar>?).self)
            else {
                dlclose(handle)
                return nil
            }

            let errcode = sym("sqlite3_errcode", as: (@convention(c) (OpaquePointer?) -> CInt).self)
            let interrupt = sym("sqlite3_interrupt", as: (@convention(c) (OpaquePointer?) -> Void).self)

            return Self(
                openV2: openV2,
                closeV2: closeV2,
                prepareV2: prepareV2,
                step: step,
                finalize: finalize,
                columnCount: columnCount,
                columnName: columnName,
                columnType: columnType,
                columnInt64: columnInt64,
                columnDouble: columnDouble,
                columnText: columnText,
                columnBytes: columnBytes,
                errmsg: errmsg,
                errcode: errcode,
                interrupt: interrupt
            )
        }
    }

    private static let lib = LibSQLiteSymbols.load()

    static func inspectDatabase(
        at url: URL,
        maxRows: Int = 500
    ) throws -> (tables: [SQLiteTableInfo], initialQuery: SQLiteQueryResult?, initialError: String?) {
        guard let lib else { throw SQLiteReaderError.libraryUnavailable }
        return try withReadOnlyConnection(at: url, lib: lib) { db in
            let tables = try listTables(db: db, lib: lib)
            if let first = tables.first {
                let quoted = quoteIdentifier(first.name)
                let sql = "SELECT * FROM \(quoted) LIMIT \(max(1, maxRows) + 1)"
                do {
                    let initialQuery = try execute(sql: sql, db: db, lib: lib, maxRows: maxRows)
                    return (tables, initialQuery, nil)
                } catch is CancellationError {
                    throw CancellationError()
                } catch {
                    return (tables, nil, error.localizedDescription)
                }
            } else {
                return (tables, nil, nil)
            }
        }
    }

    private static func listTables(
        db: OpaquePointer,
        lib: LibSQLiteSymbols
    ) throws -> [SQLiteTableInfo] {
        let sql = """
        SELECT name, type, sql
        FROM sqlite_master
        WHERE type IN ('table', 'view')
          AND name NOT LIKE 'sqlite_%'
        ORDER BY CASE type WHEN 'table' THEN 0 ELSE 1 END, name COLLATE NOCASE
        """
        let result = try execute(sql: sql, db: db, lib: lib, maxRows: 500)
        let shouldCountRows = result.rows.count <= maxQuickRowCountTables
        var remainingRowCountBudget = maxTotalQuickRowCountBudget
        var tables: [SQLiteTableInfo] = []
        tables.reserveCapacity(result.rows.count)
        for row in result.rows {
            try BackgroundWork.checkCancellation()
            guard row.count >= 3,
                  case .text(let name) = row[0],
                  case .text(let kind) = row[1] else { continue }
            let ddl: String?
            if case .text(let s) = row[2] { ddl = s } else { ddl = nil }
            let rowCount: Int?
            if shouldCountRows && kind == "table" && remainingRowCountBudget > 0 {
                let limit = min(maxQuickRowCountLimit, remainingRowCountBudget)
                let counted = quickRowCount(tableName: name, db: db, lib: lib, limit: limit)
                try BackgroundWork.checkCancellation()
                remainingRowCountBudget = max(0, remainingRowCountBudget - (counted ?? (limit + 1)))
                rowCount = counted
            } else {
                rowCount = nil
            }
            tables.append(SQLiteTableInfo(name: name, kind: kind, sql: ddl, rowCount: rowCount))
        }
        return tables
    }

    static func previewTable(
        named tableName: String,
        at url: URL,
        maxRows: Int = 500
    ) throws -> SQLiteQueryResult {
        guard let lib else { throw SQLiteReaderError.libraryUnavailable }
        return try withReadOnlyConnection(at: url, lib: lib) { db in
            let quoted = quoteIdentifier(tableName)
            let sql = "SELECT * FROM \(quoted) LIMIT \(max(1, maxRows) + 1)"
            return try execute(sql: sql, db: db, lib: lib, maxRows: maxRows)
        }
    }

    static func quoteIdentifier(_ name: String) -> String {
        let escaped = name.replacingOccurrences(of: "\"", with: "\"\"")
        return "\"\(escaped)\""
    }

    // MARK: - Private Helpers

    private static func shouldRetryImmutable(status: CInt) -> Bool {
        [sqliteBusy, sqliteLocked, sqliteReadonly, sqliteIOErr, sqliteCantOpen].contains(status)
    }

    private static func executePragma(_ sql: String, db: OpaquePointer, lib: LibSQLiteSymbols) {
        var stmt: OpaquePointer?
        if sql.withCString({ lib.prepareV2(db, $0, -1, &stmt, nil) }) == sqliteOK, let stmt {
            _ = lib.step(stmt)
            _ = lib.finalize(stmt)
        }
    }

    private static func enforceReadOnlySafety(db: OpaquePointer, lib: LibSQLiteSymbols) {
        executePragma("PRAGMA query_only = ON", db: db, lib: lib)
        executePragma("PRAGMA trusted_schema = OFF", db: db, lib: lib)
    }

    private struct RetryableSQLiteError: Error {
        let underlying: SQLiteReaderError
    }

    private struct SendableDBHandle: @unchecked Sendable {
        var pointer: OpaquePointer?
    }

    private static func runWithInterrupt<T>(
        connHandle: OpaquePointer,
        lib: LibSQLiteSymbols,
        allowImmutableRetry: Bool,
        operation: (OpaquePointer) throws -> T
    ) throws -> T {
        let handleLock = OSAllocatedUnfairLock(initialState: SendableDBHandle(pointer: connHandle))
        defer {
            handleLock.withLock { $0.pointer = nil }
            _ = lib.closeV2(connHandle)
        }
        enforceReadOnlySafety(db: connHandle, lib: lib)
        try BackgroundWork.checkCancellation()
        do {
            return try BackgroundWork.withCancellationHandler {
                try operation(connHandle)
            } onCancel: {
                handleLock.withLock { state in
                    if let db = state.pointer {
                        lib.interrupt?(db)
                    }
                }
            }
        } catch let error as SQLiteReaderError {
            if allowImmutableRetry,
               let code = lib.errcode?(connHandle),
               shouldRetryImmutable(status: code) {
                throw RetryableSQLiteError(underlying: error)
            }
            throw error
        }
    }

    private static func withReadOnlyConnection<T>(
        at url: URL,
        lib: LibSQLiteSymbols,
        operation: (OpaquePointer) throws -> T
    ) throws -> T {
        var db: OpaquePointer?
        let directFlags = sqliteOpenReadonly | sqliteOpenFullMutex
        let directStatus = url.path.withCString { cPath in
            lib.openV2(cPath, &db, directFlags, nil)
        }

        if directStatus == sqliteOK, let conn = db {
            do {
                return try runWithInterrupt(
                    connHandle: conn,
                    lib: lib,
                    allowImmutableRetry: true,
                    operation: operation
                )
            } catch is RetryableSQLiteError {
                // Fall back to immutable URI mode for WAL databases inside read-only sandbox directories.
            }
        } else {
            let status = db.flatMap { lib.errcode?($0) } ?? directStatus
            if let conn = db {
                _ = lib.closeV2(conn)
            }
            if directStatus != sqliteOK && !shouldRetryImmutable(status: status) {
                throw SQLiteReaderError.openFailed("")
            }
        }

        var immutableDB: OpaquePointer?
        let escapedPath = url.path.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? url.path
        let uri = "file:\(escapedPath)?mode=ro&immutable=1"
        let uriFlags = sqliteOpenReadonly | sqliteOpenURI | sqliteOpenFullMutex
        let uriStatus = uri.withCString { cURI in
            lib.openV2(cURI, &immutableDB, uriFlags, nil)
        }
        guard uriStatus == sqliteOK, let conn = immutableDB else {
            let msg = immutableDB.flatMap { lib.errmsg($0) }.map { String(cString: $0) } ?? ""
            if let conn = immutableDB { _ = lib.closeV2(conn) }
            throw SQLiteReaderError.openFailed(msg)
        }
        return try runWithInterrupt(
            connHandle: conn,
            lib: lib,
            allowImmutableRetry: false,
            operation: operation
        )
    }

    private static func quickRowCount(
        tableName: String,
        db: OpaquePointer,
        lib: LibSQLiteSymbols,
        limit: Int
    ) -> Int? {
        let probeLimit = limit + 1
        let sql = "SELECT COUNT(*) FROM (SELECT 1 FROM \(quoteIdentifier(tableName)) LIMIT \(probeLimit))"
        guard let result = try? execute(sql: sql, db: db, lib: lib, maxRows: 1),
              let first = result.rows.first?.first,
              case .integer(let count) = first,
              count <= Int64(limit) else {
            return nil
        }
        return Int(count)
    }

    private static func execute(
        sql: String,
        db: OpaquePointer,
        lib: LibSQLiteSymbols,
        maxRows: Int
    ) throws -> SQLiteQueryResult {
        var stmt: OpaquePointer?
        let prepStatus = sql.withCString { cSQL in
            lib.prepareV2(db, cSQL, -1, &stmt, nil)
        }
        guard prepStatus == sqliteOK, let statement = stmt else {
            let code = lib.errcode?(db) ?? prepStatus
            if code == sqliteInterruptCode || BackgroundWork.isCancelled {
                throw CancellationError()
            }
            let msg = lib.errmsg(db).map { String(cString: $0) } ?? ""
            throw SQLiteReaderError.queryFailed(msg)
        }
        defer { _ = lib.finalize(statement) }

        let colCount = Int(lib.columnCount(statement))
        let columns: [String] = (0..<colCount).map { idx in
            guard let namePtr = lib.columnName(statement, CInt(idx)) else {
                return "col_\(idx)"
            }
            return String(cString: namePtr)
        }

        var rows: [[SQLiteCellValue]] = []
        var isTruncated = false

        while true {
            try BackgroundWork.checkCancellation()
            let stepStatus = lib.step(statement)
            if stepStatus == sqliteDone {
                break
            }
            if stepStatus != sqliteRow {
                let code = lib.errcode?(db) ?? stepStatus
                if code == sqliteInterruptCode || BackgroundWork.isCancelled {
                    throw CancellationError()
                }
                let msg = lib.errmsg(db).map { String(cString: $0) } ?? ""
                throw SQLiteReaderError.queryFailed(msg)
            }

            if rows.count >= maxRows {
                isTruncated = true
                break
            }

            var row: [SQLiteCellValue] = []
            row.reserveCapacity(colCount)
            for idx in 0..<colCount {
                let colIdx = CInt(idx)
                switch lib.columnType(statement, colIdx) {
                case sqliteNull:
                    row.append(.null)
                case sqliteInteger:
                    row.append(.integer(lib.columnInt64(statement, colIdx)))
                case sqliteFloat:
                    row.append(.real(lib.columnDouble(statement, colIdx)))
                case sqliteBlob:
                    row.append(.blob(Int(lib.columnBytes(statement, colIdx))))
                case sqliteText:
                    if let ptr = lib.columnText(statement, colIdx) {
                        let byteCount = max(0, Int(lib.columnBytes(statement, colIdx)))
                        let isCellTruncated = byteCount > maxTextCellBytes
                        let clampedCount = min(byteCount, maxTextCellBytes)
                        let data = Data(bytes: ptr, count: clampedCount)
                        let decoded = BoundedFileReader.decodeUTF8Prefix(from: data, isTruncated: isCellTruncated)
                        row.append(.text(isCellTruncated ? decoded + "…" : decoded))
                    } else {
                        row.append(.text(""))
                    }
                default:
                    row.append(.null)
                }
            }
            rows.append(row)
        }

        return SQLiteQueryResult(columns: columns, rows: rows, isTruncated: isTruncated)
    }
}
