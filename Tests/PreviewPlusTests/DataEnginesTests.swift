//
//  DataEnginesTests.swift
//  PreviewPlusTests
//

import Darwin
import Foundation
import Testing

@Suite("Structured Data, CSV, and SQLite Engines")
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
          // trailing comment
          "enabled": true,
        }
        """.utf8)
        let jsoncRoot = try StructuredDataNode.parseJSON(data: jsoncData)
        #expect(jsoncRoot.children.first?.key == "enabled")

        let jsonlRoot = try StructuredDataNode.parseJSONLines(text: "{\"a\":1}\n{\"a\":2}\n")
        #expect(jsonlRoot.kind == .array)
        #expect(jsonlRoot.childCount == 2)

        let plistDict: [String: Any] = ["Title": "Preview Plus", "Build": 1]
        let plistData = try PropertyListSerialization.data(fromPropertyList: plistDict, format: .binary, options: 0)
        let plistRoot = try StructuredDataNode.parsePropertyList(data: plistData)
        #expect(plistRoot.kind == .object)
        #expect(plistRoot.childCount == 2)
    }

    @Test("Parses RFC 4180 CSV with quotes and TSV with row truncation")
    func csvAndTSVParsing() {
        let csv = #"""
        Name,Role,Note
        "Alice, B.","Admin","Says ""Hi"""
        Bob,User,Line1
        """#
        let table = CSVParser.parse(text: csv, delimiter: ",", firstRowIsHeader: true, maxRows: 100)
        #expect(table.headers == ["Name", "Role", "Note"])
        #expect(table.rows.count == 2)
        #expect(table.rows[0] == ["Alice, B.", "Admin", "Says \"Hi\""])

        let tsv = "a\tb\n1\t2\n3\t4\n5\t6\n"
        let limited = CSVParser.parse(text: tsv, delimiter: "\t", firstRowIsHeader: true, maxRows: 2)
        #expect(limited.isTruncated)
        #expect(limited.rows.count == 2)
    }

    @Test("SQLiteReader opens database read-only and reads tables and cell types")
    func sqliteReadOnlyInspector() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("PreviewPlusSQLiteTest-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let dbURL = tempDir.appendingPathComponent("sample.sqlite")
        try createSampleSQLiteDatabase(at: dbURL)

        let tables = try SQLiteReader.listTables(at: dbURL)
        #expect(tables.count == 1)
        #expect(tables[0].name == "items")
        #expect(tables[0].rowCount == 2)

        let query = try SQLiteReader.previewTable(named: "items", at: dbURL, maxRows: 1)
        #expect(query.columns == ["id", "label", "score", "payload", "extra"])
        #expect(query.rows.count == 1)
        #expect(query.isTruncated)
        #expect(query.rows[0][0] == .integer(1))
        #expect(query.rows[0][1] == .text("alpha"))
        #expect(query.rows[0][3] == .blob(4))
        #expect(query.rows[0][4] == .null)
    }

    private func createSampleSQLiteDatabase(at url: URL) throws {
        let handle = dlopen("/usr/lib/libsqlite3.dylib", RTLD_LAZY | RTLD_LOCAL)
        #expect(handle != nil)
        guard let handle else { return }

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

        let sql = """
        CREATE TABLE items (id INTEGER PRIMARY KEY, label TEXT, score REAL, payload BLOB, extra TEXT);
        INSERT INTO items VALUES (1, 'alpha', 3.5, X'CAFEBABE', NULL);
        INSERT INTO items VALUES (2, 'beta', 7.25, NULL, 'ok');
        """
        let execRC = sql.withCString { execFn(db, $0, nil, nil, nil) }
        #expect(execRC == 0)
    }
}
