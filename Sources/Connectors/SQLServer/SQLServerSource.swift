// Phase M (Hạng mục 2): Nguồn dữ liệu Microsoft SQL Server tuân thủ `DataSource` & `SourceItem`.

import ColumnStore
import Foundation
import PBIXKit

public struct SQLServerSource: DataSource {
    public let kind: SourceKind = .sqlServer
    public let address: SQLServerAddress
    public let credential: PostgresCredential
    public let query: String?

    public init(address: SQLServerAddress, credential: PostgresCredential, query: String? = nil) {
        self.address = address
        self.credential = credential
        let trimmed = query?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.query = (trimmed?.isEmpty ?? true) ? nil : trimmed
    }

    public func items() async throws -> [any SourceItem] {
        let connection = try await TDSConnection.open(address, credential: credential)
        defer { connection.close() }
        if let query {
            return [SQLServerItem(address: address, credential: credential, target: .query(query))]
        }
        let sql = """
            SELECT TABLE_SCHEMA, TABLE_NAME, TABLE_TYPE
            FROM INFORMATION_SCHEMA.TABLES
            ORDER BY CASE WHEN TABLE_TYPE = 'VIEW' THEN 0 ELSE 1 END, TABLE_SCHEMA, TABLE_NAME
            """
        let result = try await connection.executeBatch(sql)
        return result.rows.compactMap { row -> SQLServerItem? in
            guard row.count >= 3,
                  case .string(let schema) = row[0],
                  case .string(let name) = row[1],
                  case .string(let type) = row[2] else { return nil }
            let isView = type.uppercased().contains("VIEW")
            return SQLServerItem(address: address, credential: credential, target: .table(schema: schema, name: name, isView: isView))
        }
    }
}

public struct SQLServerItem: SourceItem {
    public enum Target: Sendable, Equatable {
        case table(schema: String, name: String, isView: Bool)
        case query(String)
    }

    let address: SQLServerAddress
    let credential: PostgresCredential
    public let target: Target
    public var rowCountHint: Int? { nil }
    public var columns: [SourceColumn]? { nil }

    public var name: String {
        switch target {
        case .table(let schema, let name, _): "\(schema).\(name)"
        case .query: "Query1"
        }
    }

    public var loadName: String {
        switch target {
        case .table(let schema, let name, _): "\(schema) \(name)"
        case .query: "Query1"
        }
    }

    public var kind: SourceItemKind {
        switch target {
        case .table(_, _, let isView): isView ? .view : .table
        case .query: .query
        }
    }

    public func preview(limit: Int) async throws -> TableData {
        let sql: String
        switch target {
        case .table(let schema, let name, _):
            let s = schema.replacingOccurrences(of: "]", with: "]]")
            let n = name.replacingOccurrences(of: "]", with: "]]")
            sql = "SELECT TOP (\(max(limit, 0))) * FROM [\(s)].[\(n)]"
        case .query(let q):
            sql = q
        }
        return try await run(sql, limit: limit, progress: nil)
    }

    public func load(progress: SourceProgress?) async throws -> TableData {
        let sql: String
        switch target {
        case .table(let schema, let name, _):
            let s = schema.replacingOccurrences(of: "]", with: "]]")
            let n = name.replacingOccurrences(of: "]", with: "]]")
            sql = "SELECT * FROM [\(s)].[\(n)]"
        case .query(let q):
            sql = q
        }
        return try await run(sql, limit: nil, progress: progress)
    }

    private func run(_ sql: String, limit: Int?, progress: SourceProgress?) async throws -> TableData {
        let connection = try await TDSConnection.open(address, credential: credential)
        defer { connection.close() }
        let parsed = try await connection.executeBatch(sql)
        progress?(0.7)
        let table = try Self.buildTable(from: parsed, limit: limit)
        progress?(1.0)
        return table
    }

    public static func buildTable(from result: TDSParsedResult, limit: Int? = nil) throws -> TableData {
        guard !result.columns.isEmpty else { throw SourceError.empty }
        let rows = limit.map { Array(result.rows.prefix($0)) } ?? result.rows
        var cols: [TableColumn] = []
        cols.reserveCapacity(result.columns.count)
        for (idx, meta) in result.columns.enumerated() {
            let colName = meta.name.isEmpty ? "Column\(idx + 1)" : meta.name
            switch meta.typeID {
            case 0x30, 0x34, 0x38, 0x7F, 0x26: // INT
                let vals: [Int64?] = rows.map { row in
                    guard idx < row.count, case .int64(let v) = row[idx] else { return nil }
                    return v
                }
                cols.append(TableColumn(name: colName, data: ColumnBuilder.integers(vals)))
            case 0x3B, 0x3E, 0x6D, 0x6A, 0x6C: // FLOAT / DECIMAL / NUMERIC
                let vals: [Double?] = rows.map { row in
                    guard idx < row.count, case .double(let v) = row[idx] else { return nil }
                    return v
                }
                cols.append(TableColumn(name: colName, data: ColumnBuilder.doubles(vals)))
            case 0x32, 0x68: // BIT
                let vals: [Bool?] = rows.map { row in
                    guard idx < row.count, case .bool(let v) = row[idx] else { return nil }
                    return v
                }
                cols.append(TableColumn(name: colName, data: ColumnBuilder.booleans(vals)))
            case 0x28: // DATE
                let vals: [Double?] = rows.map { row in
                    guard idx < row.count, case .date(let v) = row[idx] else { return nil }
                    return v
                }
                cols.append(TableColumn(name: colName, data: ColumnBuilder.dateTimes(vals)))
            default:
                let vals: [String?] = rows.map { row in
                    guard idx < row.count else { return nil }
                    switch row[idx] {
                    case .null: return nil
                    case .string(let s): return s
                    case .int64(let v): return String(v)
                    case .double(let v): return String(v)
                    case .bool(let v): return v ? "true" : "false"
                    case .date(let v): return String(v)
                    }
                }
                cols.append(TableColumn(name: colName, data: ColumnBuilder.strings(vals)))
            }
        }
        return try TableData(columns: cols)
    }
}
