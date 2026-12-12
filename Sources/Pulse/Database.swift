import Foundation
import CSQLite

/// One transaction per flush. A separate hourly table keeps physical key
/// frequencies independent of the finer-grained activity timeline.
final class Database {
    private var db: OpaquePointer?
    private var failure: NSError {
        NSError(domain: "Inputscape.SQLite", code: Int(sqlite3_errcode(db)),
                userInfo: [NSLocalizedDescriptionKey: String(cString: sqlite3_errmsg(db))])
    }

    init(_ file: URL) throws {
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(),
            withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        guard sqlite3_open(file.path, &db) == SQLITE_OK else {
            let error = failure
            sqlite3_close(db)
            throw error
        }
        try run("""
            PRAGMA secure_delete=ON;
            CREATE TABLE IF NOT EXISTS activity(time INTEGER PRIMARY KEY, data BLOB NOT NULL);
            CREATE TABLE IF NOT EXISTS heat(time INTEGER PRIMARY KEY, data BLOB NOT NULL);
            CREATE TABLE IF NOT EXISTS migration(done INTEGER PRIMARY KEY);
            """)
    }

    deinit { sqlite3_close(db) }

    private func run(_ sql: String) throws {
        guard sqlite3_exec(db, sql, nil, nil, nil) == SQLITE_OK else { throw failure }
    }

    private func statement<T>(_ sql: String, _ body: (OpaquePointer) throws -> T) throws -> T {
        var query: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &query, nil) == SQLITE_OK, let query else { throw failure }
        defer { sqlite3_finalize(query) }
        return try body(query)
    }

    func migrate(_ legacy: URL) throws {
        let done = try statement("SELECT done FROM migration") { sqlite3_step($0) == SQLITE_ROW }
        guard !done else { return }
        let rows = try Journal(file: legacy).minutes
        try save(rows, heat: [:], migrating: true)
    }

    func load() throws -> ([Minute], [Int: [String: Int]]) {
        var rows: [Minute] = []
        var heat: [Int: [String: Int]] = [:]
        for table in ["activity", "heat"] {
            try statement("SELECT time,data FROM \(table) ORDER BY time") { q in
                while true {
                    let result = sqlite3_step(q)
                    if result == SQLITE_DONE { break }
                    guard result == SQLITE_ROW, let bytes = sqlite3_column_blob(q, 1) else { throw failure }
                    let data = Data(bytes: bytes, count: Int(sqlite3_column_bytes(q, 1)))
                    let time = Int(sqlite3_column_int64(q, 0))
                    let counts = try JSONDecoder().decode([String: Int].self, from: data)
                    guard counts.values.allSatisfy({ $0 > 0 }) else { throw CocoaError(.fileReadCorruptFile) }
                    if table == "activity" { rows.append(Minute(time: time, counts: counts)) }
                    else { heat[time] = counts }
                }
            }
        }
        return (rows, heat)
    }

    func save(_ rows: [Minute], heat: [Int: [String: Int]], migrating: Bool = false) throws {
        try run("BEGIN IMMEDIATE")
        do {
            try write("activity", rows.map { ($0.time, $0.counts) })
            try write("heat", heat.map { ($0.key, $0.value) })
            if migrating { try run("INSERT INTO migration VALUES(1)") }
            try run("COMMIT")
        } catch {
            try? run("ROLLBACK")
            throw error
        }
    }

    private func write(_ table: String, _ entries: [(Int, [String: Int])]) throws {
        guard !entries.isEmpty else { return }
        try statement("INSERT OR REPLACE INTO \(table) VALUES(?,?)") { q in
            for (time, counts) in entries {
                let data = try JSONEncoder().encode(counts)
                try data.withUnsafeBytes { bytes in
                    defer { sqlite3_reset(q); sqlite3_clear_bindings(q) }
                    guard sqlite3_bind_int64(q, 1, Int64(time)) == SQLITE_OK,
                          sqlite3_bind_blob(q, 2, bytes.baseAddress, Int32(bytes.count), nil) == SQLITE_OK,
                          sqlite3_step(q) == SQLITE_DONE else { throw failure }
                }
            }
        }
    }

    func erase() throws {
        do { try run("BEGIN IMMEDIATE; DELETE FROM activity; DELETE FROM heat; COMMIT") }
        catch { try? run("ROLLBACK"); throw error }
    }
}
