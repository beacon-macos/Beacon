import Foundation
import SQLite3

/// Reads SQLite databases without ever opening them for writing.
nonisolated enum SQLiteReader {
    struct Failure: LocalizedError {
        let errorDescription: String?
    }

    static func query(path: String, sql: String) throws -> [[String: Any]] {
        var database: OpaquePointer?
        guard sqlite3_open_v2(path, &database, SQLITE_OPEN_READONLY, nil) == SQLITE_OK else {
            let message = database.map { String(cString: sqlite3_errmsg($0)) } ?? "Could not open \(path)."
            sqlite3_close(database)
            throw Failure(errorDescription: message)
        }
        defer { sqlite3_close(database) }
        sqlite3_busy_timeout(database, 1_000)

        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(database, sql, -1, &statement, nil) == SQLITE_OK else {
            throw Failure(errorDescription: String(cString: sqlite3_errmsg(database)))
        }
        defer { sqlite3_finalize(statement) }
        // A read-only connection still lets `VACUUM INTO` create a file, so only statements that read are run.
        guard sqlite3_stmt_readonly(statement) != 0 else {
            throw Failure(errorDescription: "Only statements that read the database are allowed.")
        }

        var rows: [[String: Any]] = []
        while true {
            let status = sqlite3_step(statement)
            if status == SQLITE_DONE { break }
            guard status == SQLITE_ROW else {
                throw Failure(errorDescription: String(cString: sqlite3_errmsg(database)))
            }
            var row: [String: Any] = [:]
            for column in 0..<sqlite3_column_count(statement) {
                let name = String(cString: sqlite3_column_name(statement, column))
                row[name] = value(of: statement, at: column)
            }
            rows.append(row)
        }
        return rows
    }

    private static func value(of statement: OpaquePointer?, at column: Int32) -> Any {
        switch sqlite3_column_type(statement, column) {
        case SQLITE_INTEGER:
            return sqlite3_column_int64(statement, column)
        case SQLITE_FLOAT:
            return sqlite3_column_double(statement, column)
        case SQLITE_TEXT:
            return sqlite3_column_text(statement, column).map { String(cString: $0) } ?? NSNull()
        case SQLITE_BLOB:
            guard let bytes = sqlite3_column_blob(statement, column) else { return NSNull() }
            let data = Data(bytes: bytes, count: Int(sqlite3_column_bytes(statement, column)))
            return String(data: data, encoding: .utf8) ?? NSNull()
        default:
            return NSNull()
        }
    }
}
