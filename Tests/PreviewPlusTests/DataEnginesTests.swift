//
//  DataEnginesTests.swift
//  PreviewPlusTests
//

import Darwin
import Foundation
import PreviewCore
import Testing

@Suite("Structured Data, TSV, and SQLite Engines")
struct DataEnginesTests {
    @Test("Parses JSON, JSONC, JSONL, and Plist lazily")
    func structuredTreeParsing() throws {
        let jsonData = Data(#"{"name": "Preview Plus", "items": [1, 2, true, null]}"#.utf8)
        let jsonRoot = try StructuredDataNode.parseJSON(data: jsonData)
        #expect(jsonRoot.kind == .object)
        #expect(jsonRoot.children.count == 2)
        let itemsNode = jsonRoot.children.first { $0.key == "items" }
        #expect(itemsNode?.kind == .array)
        #expect(itemsNode?.children.count == 4)
        #expect(itemsNode?.children[2].kind == .boolean)
        #expect(itemsNode?.children[3].kind == .null)
        #expect(itemsNode?.children[0].keyPath == "$.items[0]")

        let jsoncData = Data("""
        {
          "url": "https://example.com",
          // trailing comment
          "enabled": true, // comment after comma
        }
        """.utf8)
        let jsoncRoot = try StructuredDataNode.parseJSON(data: jsoncData)
        #expect(jsoncRoot.children.first { $0.key == "enabled" }?.displayValue == "true")
        #expect(jsoncRoot.children.first { $0.key == "url" }?.rawCopyString == "https://example.com")

        let bomJSON = Data([0xEF, 0xBB, 0xBF]) + Data(#"{"bom": 1}"#.utf8)
        let bomRoot = try StructuredDataNode.parseJSON(data: bomJSON)
        #expect(bomRoot.children.first?.key == "bom")
        #expect(bomRoot.rawCopyString.contains("\"bom\""))

        let (jsonlRoot, isTruncated) = try StructuredDataNode.parseJSONLines(text: "{\"a\":1}\n{\"a\":2}\n")
        #expect(!isTruncated)
        #expect(jsonlRoot.kind == .array)
        #expect(jsonlRoot.childCount == 2)

        let json5Root = try StructuredDataNode.parseJSON(data: Data("{ /* note */ trailing: 'ok', }".utf8))
        #expect(json5Root.kind == .object)
        #expect(json5Root.children.first?.rawCopyString == "ok")

        let utf16JSON = Data([0xFF, 0xFE]) + "{ \"k\": 1 }".data(using: .utf16LittleEndian)!
        let utf16Root = try StructuredDataNode.parseJSON(data: utf16JSON)
        #expect(utf16Root.children.first?.key == "k")

        let plistDict: [String: Any] = ["Title": "Preview Plus", "Build": 1]
        let plistData = try PropertyListSerialization.data(fromPropertyList: plistDict, format: .binary, options: 0)
        let plistRoot = try StructuredDataNode.parsePropertyList(data: plistData)
        #expect(plistRoot.kind == .object)
        #expect(plistRoot.childCount == 2)
    }

    @Test("Parses TSV with quoted fields, row truncation, and column caps")
    func tsvParsing() {
        let quotedTSV = "Name\tRole\tNote\n\"Alice\tB.\"\t\"Admin\"\t\"Says \"\"Hi\"\"\"\nBob\tUser\tLine1\n"
        let table = CSVParser.parse(text: quotedTSV, delimiter: "\t", firstRowIsHeader: true, maxRows: 100)
        #expect(table.headers == ["Name", "Role", "Note"])
        #expect(table.rows.count == 2)
        #expect(table.rows[0] == ["Alice\tB.", "Admin", "Says \"Hi\""])

        let tsv = "a\tb\n1\t2\n3\t4\n5\t6\n"
        let limited = CSVParser.parse(text: tsv, delimiter: "\t", firstRowIsHeader: true, maxRows: 2)
        #expect(limited.rowsTruncated)
        #expect(!limited.columnsTruncated)
        #expect(limited.isTruncated)
        #expect(limited.rows.count == 2)

        let exact = CSVParser.parse(text: "a\tb\n1\t2\n3\t4\n", delimiter: "\t", firstRowIsHeader: true, maxRows: 2)
        #expect(!exact.isTruncated)
        #expect(exact.rows.count == 2)

        let wide = CSVParser.parse(text: "c1\tc2\tc3\tc4\n1\t2\t3\t4\n", delimiter: "\t", firstRowIsHeader: true, maxRows: 10, maxColumns: 2)
        #expect(wide.columnCount == 2)
        #expect(wide.columnsTruncated)
        #expect(!wide.rowsTruncated)
        #expect(wide.isTruncated)

        let trailingEmptyQuoted = CSVParser.parse(text: "a,b\n\"\",\"\"", delimiter: ",", firstRowIsHeader: true, maxRows: 10)
        #expect(trailingEmptyQuoted.rows.count == 1)
        #expect(trailingEmptyQuoted.rows[0] == ["", ""])

        #expect(CSVParser.detectDelimiter(in: "id|name|score\n1|Alice|10\n") == "|")
        #expect(CSVParser.detectDelimiter(in: "id;name;score\n1;\"a|b\";10\n") == ";")
    }

    @Test("Extracts embedded XML plist from provisioning profile data")
    func provisioningProfileParsing() throws {
        let plistDict: [String: Any] = ["AppIDName": "Preview Plus", "TeamName": "Preview Team"]
        let plistData = try PropertyListSerialization.data(fromPropertyList: plistDict, format: .xml, options: 0)
        var cmsWrapped = Data([0x30, 0x82, 0x01, 0x00, 0x06, 0x09])
        cmsWrapped.append(plistData)
        cmsWrapped.append(Data([0x31, 0x82, 0x00, 0x20]))

        let root = try StructuredDataNode.parseProvisioningProfile(data: cmsWrapped)
        #expect(root.kind == .object)
        #expect(root.children.first { $0.key == "AppIDName" }?.rawCopyString == "Preview Plus")
        #expect(root.children.first { $0.key == "TeamName" }?.rawCopyString == "Preview Team")
    }

    @Test("SQLiteReader opens database read-only, bounds large text, and reads cell types")
    func sqliteReadOnlyInspector() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("PreviewPlusSQLiteTest-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let dbURL = tempDir.appendingPathComponent("sample.sqlite")
        try createSampleSQLiteDatabase(at: dbURL)

        let (tables, initialQuery, initialError) = try SQLiteReader.inspectDatabase(at: dbURL, maxRows: 1)
        #expect(initialError == nil)
        #expect(tables.count == 1)
        #expect(tables[0].name == "items")
        #expect(tables[0].rowCount == 2)
        #expect(initialQuery?.rows.count == 1)

        let query = try SQLiteReader.previewTable(named: "items", at: dbURL, maxRows: 2)
        #expect(query.columns == ["id", "label", "score", "payload", "extra"])
        #expect(query.rows.count == 2)
        #expect(!query.isTruncated)
        #expect(query.rows[0][0] == .integer(1))
        #expect(query.rows[0][1] == .text("alpha"))
        #expect(query.rows[0][2] == .real(3.5))
        #expect(query.rows[0][3] == .blob(4))
        #expect(query.rows[0][4] == .null)
        if case .text(let bigText) = query.rows[1][4] {
            #expect(bigText.hasSuffix("…"))
            #expect(bigText.utf8.count <= 32 * 1024 + 4)
        } else {
            Issue.record("Expected truncated text cell")
        }
    }

    @Test("CSVParser handles CRLF, multiline quoted fields, and unclosed trailing quotes")
    func csvEdgeCases() {
        let crlfMultiline = "id,note\r\n1,\"line1\r\nline2\"\r\n2,\"unclosed"
        let table = CSVParser.parse(text: crlfMultiline, delimiter: ",", firstRowIsHeader: true, maxRows: 10)
        #expect(table.headers == ["id", "note"])
        #expect(table.rows.count == 2)
        #expect(table.rows[0] == ["1", "line1\r\nline2"])
        #expect(table.rows[1] == ["2", "unclosed"])
    }

    @Test("StructuredDataNode prewarm materializes tree up to requested depth")
    func structuredDataPrewarm() throws {
        let nestedData = Data(#"{"a": {"b": {"c": 1}}, "x": [10, 20]}"#.utf8)
        let root = try StructuredDataNode.parseJSON(data: nestedData)
        root.prewarm(depth: 2, maxNodes: 50)
        #expect(root.children.first { $0.key == "a" }?.children.first?.key == "b")
    }

    @Test("SQLiteReader supports WAL in read-only dirs, quoted names, views, truncation, and cancellation")
    func sqliteWalQuotedViewsAndCancellation() async throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("PreviewPlusSQLiteEdge-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer {
            try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: tempDir.path)
            try? FileManager.default.removeItem(at: tempDir)
        }

        let dbURL = tempDir.appendingPathComponent("wal.sqlite")
        let handle = dlopen("/usr/lib/libsqlite3.dylib", RTLD_LAZY | RTLD_LOCAL)
        let dylib = try #require(handle)
        defer { dlclose(dylib) }

        typealias OpenFn = @convention(c) (UnsafePointer<CChar>?, UnsafeMutablePointer<OpaquePointer?>?) -> CInt
        typealias ExecFn = @convention(c) (OpaquePointer?, UnsafePointer<CChar>?, UnsafeMutableRawPointer?, UnsafeMutableRawPointer?, UnsafeMutablePointer<UnsafeMutablePointer<CChar>?>?) -> CInt
        typealias CloseFn = @convention(c) (OpaquePointer?) -> CInt

        let openFn = unsafeBitCast(dlsym(dylib, "sqlite3_open"), to: OpenFn.self)
        let execFn = unsafeBitCast(dlsym(dylib, "sqlite3_exec"), to: ExecFn.self)
        let closeFn = unsafeBitCast(dlsym(dylib, "sqlite3_close"), to: CloseFn.self)

        var db: OpaquePointer?
        #expect(dbURL.path.withCString { openFn($0, &db) } == 0)
        let conn = try #require(db)
        let setupSQL = """
        PRAGMA journal_mode = WAL;
        CREATE TABLE "my ""weird"" table" (id INTEGER PRIMARY KEY, val TEXT);
        INSERT INTO "my ""weird"" table" VALUES (1, 'one'), (2, 'two'), (3, 'three');
        CREATE VIEW slow_view AS
        WITH RECURSIVE cnt(x) AS (
            SELECT 1
            UNION ALL
            SELECT x + 1 FROM cnt WHERE x < 50000000
        )
        SELECT COUNT(*) AS total FROM cnt;
        CREATE VIEW fast_view AS SELECT id, val FROM "my ""weird"" table";
        """
        #expect(setupSQL.withCString { execFn(conn, $0, nil, nil, nil) } == 0)
        #expect(closeFn(conn) == 0)

        // Read-only directory forces immutable fallback for WAL databases
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: tempDir.path)
        let (tables, initialQuery, initialError) = try SQLiteReader.inspectDatabase(at: dbURL, maxRows: 2)
        #expect(initialError == nil)
        #expect(tables.contains(where: { $0.name == #"my "weird" table"# && $0.kind == "table" }))
        #expect(tables.contains(where: { $0.name == "fast_view" && $0.kind == "view" }))
        #expect(initialQuery?.isTruncated == true)
        #expect(initialQuery?.rows.count == 2)

        let viewResult = try SQLiteReader.previewTable(named: "fast_view", at: dbURL, maxRows: 10)
        #expect(viewResult.rows.count == 3)
        #expect(!viewResult.isTruncated)

        // Verify query cancellation interrupts a heavy recursive CTE quickly
        let start = CFAbsoluteTimeGetCurrent()
        let task = Task {
            try await BackgroundWork.run(priority: .userInitiated) {
                try SQLiteReader.previewTable(named: "slow_view", at: dbURL, maxRows: 10)
            }
        }
        try await Task.sleep(for: .milliseconds(80))
        task.cancel()
        do {
            _ = try await task.value
            Issue.record("Expected cancelled SQLite query to throw CancellationError")
        } catch is CancellationError {
            #expect(CFAbsoluteTimeGetCurrent() - start < 2.0)
        }
    }

    private func createSampleSQLiteDatabase(at url: URL) throws {
        let handle = dlopen("/usr/lib/libsqlite3.dylib", RTLD_LAZY | RTLD_LOCAL)
        #expect(handle != nil)
        guard let handle else { return }
        defer { dlclose(handle) }

        typealias OpenFn = @convention(c) (UnsafePointer<CChar>?, UnsafeMutablePointer<OpaquePointer?>?) -> CInt
        typealias ExecFn = @convention(c) (OpaquePointer?, UnsafePointer<CChar>?, UnsafeMutableRawPointer?, UnsafeMutableRawPointer?, UnsafeMutablePointer<UnsafeMutablePointer<CChar>?>?) -> CInt
        typealias CloseFn = @convention(c) (OpaquePointer?) -> CInt

        let openFn = unsafeBitCast(dlsym(handle, "sqlite3_open"), to: OpenFn.self)
        let execFn = unsafeBitCast(dlsym(handle, "sqlite3_exec"), to: ExecFn.self)
        let closeFn = unsafeBitCast(dlsym(handle, "sqlite3_close"), to: CloseFn.self)

        var db: OpaquePointer?
        let rc = url.path.withCString { openFn($0, &db) }
        #expect(rc == 0)
        guard let db else { return }
        defer { _ = closeFn(db) }

        let hugeText = String(repeating: "x", count: 40_000)
        let sql = """
        CREATE TABLE items (id INTEGER PRIMARY KEY, label TEXT, score REAL, payload BLOB, extra TEXT);
        INSERT INTO items VALUES (1, 'alpha', 3.5, X'CAFEBABE', NULL);
        INSERT INTO items VALUES (2, 'beta', 7.25, NULL, '\(hugeText)');
        """
        let execRC = sql.withCString { execFn(db, $0, nil, nil, nil) }
        #expect(execRC == 0)
    }
}
