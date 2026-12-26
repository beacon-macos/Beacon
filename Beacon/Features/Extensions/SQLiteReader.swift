import Foundation
import SQLite3

nonisolated enum SQLiteReader {
    struct Failure: LocalizedError {
        let errorDescription: String?
    }

    struct Location {
        let path: String
        /// Reads the file without looking for its write-ahead log, which SQLite needs when the log was deleted.
        let isImmutable: Bool

        init(path: String, isImmutable: Bool) {
            self.path = path
            self.isImmutable = isImmutable
        }

        /// Accepts a path or `file:<percent-encoded path>?immutable=1`. SQLite's other URI parameters are refused
        /// because they can change which file is opened and how.
        init(_ location: String) throws {
            guard location.lowercased().hasPrefix("file:") else {
                self.init(path: location, isImmutable: false)
                return
            }
            let parts = location.dropFirst("file:".count).split(separator: "?", maxSplits: 1, omittingEmptySubsequences: false)
            guard let path = parts[0].removingPercentEncoding, path.hasPrefix("/"),
                  parts.count == 1 || parts[1] == "immutable=1" else {
                throw Failure(errorDescription: "Only “?immutable=1” may follow the path of a database.")
            }
            self.init(path: path, isImmutable: parts.count == 2)
        }
    }

    private static let maximumRowCount = 10_000
    private static let maximumValueSize: Int32 = 16_000_000
    private static let busyTimeoutInMilliseconds: Int32 = 1_000
    private static let instructionsBetweenDeadlineChecks: Int32 = 10_000

    static func query(_ location: Location, sql: String, timeLimit: Double) throws -> [[String: Any]] {
        let database = try open(location)
        defer { sqlite3_close(database) }
        sqlite3_busy_timeout(database, busyTimeoutInMilliseconds)
        sqlite3_limit(database, SQLITE_LIMIT_LENGTH, maximumValueSize)

        let deadline = UnsafeMutablePointer<TimeInterval>.allocate(capacity: 1)
        deadline.initialize(to: ProcessInfo.processInfo.systemUptime + timeLimit)
        defer { deadline.deallocate() }
        interruptQueries(of: database, after: deadline)
        allowOnlyPlainQueries(of: database)

        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(database, sql, -1, &statement, nil) == SQLITE_OK else {
            throw lastFailure(of: database)
        }
        defer { sqlite3_finalize(statement) }
        // A read-only connection still lets `VACUUM INTO` create a file, so only statements that read are run.
        guard sqlite3_stmt_readonly(statement) != 0 else {
            throw Failure(errorDescription: "Only statements that read the database are allowed.")
        }
        return try rows(of: statement, in: database)
    }

    private static func open(_ location: Location) throws -> OpaquePointer? {
        guard let encodedPath = location.path.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) else {
            throw Failure(errorDescription: "Could not open \(location.path).")
        }
        let uri = "file:" + encodedPath + (location.isImmutable ? "?immutable=1" : "")
        var database: OpaquePointer?
        guard sqlite3_open_v2(uri, &database, SQLITE_OPEN_READONLY | SQLITE_OPEN_URI, nil) == SQLITE_OK else {
            defer { sqlite3_close(database) }
            throw database.map(lastFailure) ?? Failure(errorDescription: "Could not open \(location.path).")
        }
        return database
    }

    /// A query can run forever, for example with a recursive expression. The deadline must outlive the queries.
    private static func interruptQueries(of database: OpaquePointer?, after deadline: UnsafeMutablePointer<TimeInterval>) {
        sqlite3_progress_handler(database, instructionsBetweenDeadlineChecks, { deadline in
            guard let deadline = deadline?.assumingMemoryBound(to: TimeInterval.self).pointee else { return 1 }
            return ProcessInfo.processInfo.systemUptime > deadline ? 1 : 0
        }, deadline)
    }

    /// Attaching a database would reach files the extension may not read, so only plain queries are allowed.
    private static func allowOnlyPlainQueries(of database: OpaquePointer?) {
        sqlite3_set_authorizer(database, { _, action, _, _, _, _ in
            switch action {
            case SQLITE_SELECT, SQLITE_READ, SQLITE_FUNCTION, SQLITE_RECURSIVE: SQLITE_OK
            default: SQLITE_DENY
            }
        }, nil)
    }

    private static func rows(of statement: OpaquePointer?, in database: OpaquePointer?) throws -> [[String: Any]] {
        var rows: [[String: Any]] = []
        while true {
            let status = sqlite3_step(statement)
            if status == SQLITE_DONE { return rows }
            guard status == SQLITE_ROW else { throw lastFailure(of: database) }
            guard rows.count < maximumRowCount else {
                throw Failure(errorDescription: "The query returned more than \(maximumRowCount) rows.")
            }
            rows.append(currentRow(of: statement))
        }
    }

    private static func currentRow(of statement: OpaquePointer?) -> [String: Any] {
        var row: [String: Any] = [:]
        for column in 0..<sqlite3_column_count(statement) {
            let name = String(cString: sqlite3_column_name(statement, column))
            row[name] = value(of: statement, at: column)
        }
        return row
    }

    private static func lastFailure(of database: OpaquePointer?) -> Failure {
        Failure(errorDescription: String(cString: sqlite3_errmsg(database)))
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
