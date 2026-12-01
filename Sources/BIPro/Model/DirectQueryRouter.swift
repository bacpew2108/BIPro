// Phase P Hướng B (P2-02): Bộ định tuyến DirectQuery thực trên SQL (PostgreSQL, MySQL, SQL Server, SQLite).
// Tái sử dụng trực tiếp `SQLFoldingEngine` (`SQLSelectPlan`) kèm bộ nhớ đệm TTL và giới hạn dòng an toàn.
import ColumnStore
import Connectors
import Foundation
import SQLite3

public enum TableStorageMode: String, Codable, Equatable, Sendable, CaseIterable {
    case `import` = "import"
    case directQuery = "directQuery"
    case dual = "dual"

    /// Ánh xạ sang giá trị `Partition.Mode` trong SQLite `metadata.sqlitedb` của VertiPaq (0 = Import, 1 = DirectQuery, 2 = Dual).
    public var partitionModeValue: Int {
        switch self {
        case .import: return 0
        case .directQuery: return 1
        case .dual: return 2
        }
    }

    public init(partitionModeValue: Int) {
        switch partitionModeValue {
        case 1: self = .directQuery
        case 2: self = .dual
        default: self = .import
        }
    }
}

public struct DirectQueryConfig: Equatable, Sendable, Codable {
    public var maxRows: Int
    public var timeoutSeconds: Int
    public var cacheTTLSeconds: TimeInterval
    public var maxParallelConnections: Int

    public init(maxRows: Int = 100_000, timeoutSeconds: Int = 30, cacheTTLSeconds: TimeInterval = 15, maxParallelConnections: Int = 6) {
        self.maxRows = max(100, min(maxRows, 1_000_000))
        self.timeoutSeconds = max(5, min(timeoutSeconds, 600))
        self.cacheTTLSeconds = max(0, cacheTTLSeconds)
        self.maxParallelConnections = max(1, min(maxParallelConnections, 20))
    }
}

public struct DirectQueryEndpoint: Equatable, Sendable {
    public var dialect: SQLDialect
    public var location: String
    public var schema: String?
    public var table: String

    public init(dialect: SQLDialect, location: String, schema: String? = nil, table: String) {
        self.dialect = dialect
        self.location = location
        self.schema = schema
        self.table = table
    }
}

public struct DirectQueryResult: Sendable {
    public let sql: String
    public let table: TableData
    public let elapsed: Duration
    public let fromCache: Bool
}

public actor DirectQueryRouter {
    private struct CacheEntry {
        let table: TableData
        let sql: String
        let storedAt: Date
    }

    private var cache: [String: CacheEntry] = [:]
    public var config: DirectQueryConfig

    public init(config: DirectQueryConfig = DirectQueryConfig()) {
        self.config = config
    }

    public func clearCache() {
        cache.removeAll()
    }

    /// Sinh SQL trực tiếp từ đặc tả nhóm/lọc/tổng hợp (tái dùng `SQLSelectPlan`) có ép giới hạn dòng `config.maxRows`.
    public func buildSQL(
        endpoint: DirectQueryEndpoint,
        groupBy: [String] = [],
        aggregates: [SQLAggregateSpec] = [],
        filters: [SQLFilterExpr] = [],
        orderBy: [SQLSortSpec] = [],
        limit: Int? = nil
    ) -> String {
        let effectiveLimit = min(limit ?? config.maxRows, config.maxRows)
        let plan = SQLSelectPlan(
            dialect: endpoint.dialect,
            schema: endpoint.schema,
            table: endpoint.table,
            filters: filters,
            groupBy: groupBy,
            aggregates: aggregates,
            orderBy: orderBy,
            limit: effectiveLimit
        )
        return plan.renderSQL()
    }

    /// Thực thi truy vấn DirectQuery (hỗ trợ chạy thực trực tiếp trên tệp SQLite hoặc qua connector SQL Server / PostgreSQL / MySQL).
    public func execute(
        endpoint: DirectQueryEndpoint,
        groupBy: [String] = [],
        aggregates: [SQLAggregateSpec] = [],
        filters: [SQLFilterExpr] = [],
        orderBy: [SQLSortSpec] = [],
        limit: Int? = nil,
        bypassCache: Bool = false,
        credentials: CredentialVault = .shared
    ) async throws -> DirectQueryResult {
        let start = ContinuousClock.now
        let sql = buildSQL(endpoint: endpoint, groupBy: groupBy, aggregates: aggregates, filters: filters, orderBy: orderBy, limit: limit)
        let cacheKey = "\(endpoint.dialect.rawValue)|\(endpoint.location)|\(sql)"

        if !bypassCache, config.cacheTTLSeconds > 0, let hit = cache[cacheKey],
           Date().timeIntervalSince(hit.storedAt) <= config.cacheTTLSeconds {
            return DirectQueryResult(sql: hit.sql, table: hit.table, elapsed: ContinuousClock.now - start, fromCache: true)
        }

        let tableData: TableData
        switch endpoint.dialect {
        case .sqlite:
            tableData = try Self.runSQLiteQuery(path: endpoint.location, sql: sql)
        case .postgres:
            let parsed = PostgresLocation("\(endpoint.location)\n\(sql)")
            guard let cred = credentials.credential(for: parsed.address.server) else {
                throw SourceError.authentication("Credentials required for PostgreSQL DirectQuery (\(parsed.address.server))")
            }
            let items = try await PostgresSource(address: parsed.address, credential: cred, query: sql).items()
            guard let first = items.first else { throw SourceError.empty }
            tableData = try await first.load(progress: nil)
        case .mysql:
            let parsed = PostgresLocation("\(endpoint.location)\n\(sql)")
            let addr = MySQLAddress(server: parsed.address.server, database: parsed.address.database)
            let vault = credentials === CredentialVault.shared ? CredentialVault.mysql : credentials
            guard let cred = vault.credential(for: addr.server) else {
                throw SourceError.authentication("Credentials required for MySQL DirectQuery (\(addr.server))")
            }
            let items = try await MySQLSource(address: addr, credential: cred, query: sql).items()
            guard let first = items.first else { throw SourceError.empty }
            tableData = try await first.load(progress: nil)
        case .sqlServer:
            let parsed = PostgresLocation("\(endpoint.location)\n\(sql)")
            let addr = SQLServerAddress(server: parsed.address.server, database: parsed.address.database)
            let vault = credentials === CredentialVault.shared ? CredentialVault.sqlServer : credentials
            guard let cred = vault.credential(for: addr.server) else {
                throw SourceError.authentication("Credentials required for SQL Server DirectQuery (\(addr.server))")
            }
            let items = try await SQLServerSource(address: addr, credential: cred, query: sql).items()
            guard let first = items.first else { throw SourceError.empty }
            tableData = try await first.load(progress: nil)
        }

        if config.cacheTTLSeconds > 0 {
            cache[cacheKey] = CacheEntry(table: tableData, sql: sql, storedAt: Date())
        }
        return DirectQueryResult(sql: sql, table: tableData, elapsed: ContinuousClock.now - start, fromCache: false)
    }

    private static func runSQLiteQuery(path: String, sql: String) throws -> TableData {
        var db: OpaquePointer?
        guard sqlite3_open_v2(path, &db, SQLITE_OPEN_READONLY, nil) == SQLITE_OK, let db else {
            let msg = db.flatMap { String(cString: sqlite3_errmsg($0)) } ?? "Cannot open SQLite file"
            if let db { sqlite3_close(db) }
            throw SourceError.unreadable(msg)
        }
        defer { sqlite3_close(db) }

        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK, let stmt else {
            throw SourceError.unreadable(String(cString: sqlite3_errmsg(db)))
        }
        defer { sqlite3_finalize(stmt) }

        let colCount = Int(sqlite3_column_count(stmt))
        let colNames: [String] = (0..<colCount).map { i in
            sqlite3_column_name(stmt, Int32(i)).map { String(cString: $0) } ?? "Column\(i + 1)"
        }
        var rawCols: [[StoredValue]] = Array(repeating: [], count: colCount)
        while sqlite3_step(stmt) == SQLITE_ROW {
            for c in 0..<colCount {
                let idx = Int32(c)
                switch sqlite3_column_type(stmt, idx) {
                case SQLITE_NULL:
                    rawCols[c].append(.blank)
                case SQLITE_INTEGER:
                    rawCols[c].append(.integer(sqlite3_column_int64(stmt, idx)))
                case SQLITE_FLOAT:
                    rawCols[c].append(.double(sqlite3_column_double(stmt, idx)))
                default:
                    if let txt = sqlite3_column_text(stmt, idx) {
                        rawCols[c].append(.string(String(cString: txt)))
                    } else {
                        rawCols[c].append(.blank)
                    }
                }
            }
        }

        var columns: [TableColumn] = []
        for c in 0..<colCount {
            let vals = rawCols[c]
            let hasDouble = vals.contains { if case .double = $0 { return true }; return false }
            let hasString = vals.contains { if case .string = $0 { return true }; return false }
            if hasString {
                let strs: [String?] = vals.map { v in
                    switch v {
                    case .blank: return nil
                    case .string(let s): return s
                    case .integer(let i): return String(i)
                    case .double(let d): return String(d)
                    default: return nil
                    }
                }
                columns.append(TableColumn(name: colNames[c], data: ColumnBuilder.strings(strs)))
            } else if hasDouble {
                let dbls: [Double?] = vals.map { v in
                    switch v {
                    case .double(let d): return d
                    case .integer(let i): return Double(i)
                    default: return nil
                    }
                }
                columns.append(TableColumn(name: colNames[c], data: ColumnBuilder.doubles(dbls)))
            } else {
                let ints: [Int64?] = vals.map { v in
                    if case .integer(let i) = v { return i }
                    return nil
                }
                columns.append(TableColumn(name: colNames[c], data: ColumnBuilder.integers(ints)))
            }
        }
        return try TableData(columns: columns)
    }
}
