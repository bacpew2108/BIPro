// Phase M (Hạng mục 2): Nguồn dữ liệu MySQL / MariaDB tuân thủ `DataSource` & `SourceItem`.

import ColumnStore
import Foundation
import PBIXKit

public struct MySQLSource: DataSource {
    public let kind: SourceKind = .mysql
    public let address: MySQLAddress
    public let credential: PostgresCredential
    public let query: String?

    public init(address: MySQLAddress, credential: PostgresCredential, query: String? = nil) {
        self.address = address
        self.credential = credential
        let trimmed = query?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.query = (trimmed?.isEmpty ?? true) ? nil : trimmed
    }

    public func items() async throws -> [any SourceItem] {
        let connection = try await MySQLConnection.open(address, credential: credential)
        defer { connection.close() }
        if let query {
            return [MySQLItem(address: address, credential: credential, target: .query(query), rowCountHint: nil)]
        }
        let escapedDB = address.database.replacingOccurrences(of: "'", with: "''")
        let sql = """
            SELECT TABLE_NAME, TABLE_TYPE, TABLE_ROWS
            FROM information_schema.tables
            WHERE TABLE_SCHEMA = '\(escapedDB)'
            ORDER BY CASE WHEN TABLE_TYPE = 'VIEW' THEN 0 ELSE 1 END, TABLE_NAME
            """
        return try await connection.rows(sql).compactMap { row -> MySQLItem? in
            guard row.count >= 2, let name = row[0] else { return nil }
            let isView = (row[1] ?? "").uppercased().contains("VIEW")
            let hint = row.count >= 3 ? row[2].flatMap(Int.init).flatMap { $0 > 0 ? $0 : nil } : nil
            return MySQLItem(address: address, credential: credential, target: .table(name: name, isView: isView), rowCountHint: isView ? nil : hint)
        }
    }
}

public struct MySQLItem: SourceItem {
    public enum Target: Sendable, Equatable {
        case table(name: String, isView: Bool)
        case query(String)
    }

    let address: MySQLAddress
    let credential: PostgresCredential
    public let target: Target
    public let rowCountHint: Int?
    public var columns: [SourceColumn]? { nil }

    public var name: String {
        switch target {
        case .table(let name, _): name
        case .query: "Query1"
        }
    }

    public var kind: SourceItemKind {
        switch target {
        case .table(_, let isView): isView ? .view : .table
        case .query: .query
        }
    }

    private var selectAll: String {
        switch target {
        case .table(let name, _):
            let escaped = name.replacingOccurrences(of: "`", with: "``")
            return "SELECT * FROM `\(escaped)`"
        case .query(let sql):
            return sql
        }
    }

    public func preview(limit: Int) async throws -> TableData {
        switch target {
        case .table: try await run(selectAll + " LIMIT \(max(limit, 0))", limit: limit, progress: nil)
        case .query: try await run(selectAll, limit: limit, progress: nil)
        }
    }

    public func load(progress: SourceProgress?) async throws -> TableData {
        try await run(selectAll, limit: nil, progress: progress)
    }

    private func run(_ sql: String, limit: Int?, progress: SourceProgress?) async throws -> TableData {
        let connection = try await MySQLConnection.open(address, credential: credential)
        defer { connection.close() }
        var builder: MySQLTableBuilder?
        var count = 0
        let expected = Double(rowCountHint ?? 0)
        try await connection.query(sql, onColumns: { cols in
            builder = MySQLTableBuilder(columns: cols)
        }, onRow: { row in
            builder?.append(row)
            count += 1
            if let progress, expected > 0, count & 0xFFF == 0 {
                progress(min(Double(count) / expected, 0.99))
            }
            return limit.map { count < $0 } ?? true
        })
        guard let builder else { throw SourceError.empty }
        return try builder.finish()
    }
}

/// Dựng `TableData` từ các cột và hàng văn bản của MySQL Protocol v10.
public struct MySQLTableBuilder {
    enum Kind { case int64, double, boolean, dateTime, string }

    private let defs: [MySQLColumnDef]
    private let kinds: [Kind]
    private var ints: [[Int64?]]
    private var doubles: [[Double?]]
    private var bools: [[Bool?]]
    private var dates: [[Double?]]
    private var strings: [[String?]]

    public init(columns: [MySQLColumnDef]) {
        self.defs = columns
        self.kinds = columns.map { Self.mapType($0.fieldType) }
        self.ints = Array(repeating: [], count: columns.count)
        self.doubles = Array(repeating: [], count: columns.count)
        self.bools = Array(repeating: [], count: columns.count)
        self.dates = Array(repeating: [], count: columns.count)
        self.strings = Array(repeating: [], count: columns.count)
    }

    static func mapType(_ fieldType: UInt8) -> Kind {
        switch fieldType {
        case 0x01, 0x02, 0x03, 0x08, 0x09, 0x0D: return .int64 // TINY, SHORT, LONG, LONGLONG, INT24, YEAR
        case 0x00, 0x04, 0x05, 0xF6: return .double // DECIMAL, FLOAT, DOUBLE, NEWDECIMAL
        case 0x10: return .boolean // BIT
        case 0x07, 0x0A, 0x0C, 0x0E: return .dateTime // TIMESTAMP, DATE, DATETIME, NEWDATE
        default: return .string
        }
    }

    public mutating func append(_ row: [String?]) {
        for i in 0..<defs.count {
            let raw = i < row.count ? row[i] : nil
            switch kinds[i] {
            case .int64:
                ints[i].append(raw.flatMap { Int64($0.trimmingCharacters(in: .whitespaces)) })
            case .double:
                doubles[i].append(raw.flatMap { Double($0.trimmingCharacters(in: .whitespaces)) })
            case .boolean:
                if let raw {
                    let t = raw.trimmingCharacters(in: .whitespaces).lowercased()
                    bools[i].append(t == "1" || t == "true" || raw.utf8.first == 1)
                } else {
                    bools[i].append(nil)
                }
            case .dateTime:
                dates[i].append(raw.flatMap(Self.parseMySQLDate))
            case .string:
                strings[i].append(raw)
            }
        }
    }

    public func finish() throws -> TableData {
        var cols: [TableColumn] = []
        cols.reserveCapacity(defs.count)
        for i in 0..<defs.count {
            let name = defs[i].name.isEmpty ? "Column\(i + 1)" : defs[i].name
            switch kinds[i] {
            case .int64: cols.append(TableColumn(name: name, data: ColumnBuilder.integers(ints[i])))
            case .double: cols.append(TableColumn(name: name, data: ColumnBuilder.doubles(doubles[i])))
            case .boolean: cols.append(TableColumn(name: name, data: ColumnBuilder.booleans(bools[i])))
            case .dateTime: cols.append(TableColumn(name: name, data: ColumnBuilder.dateTimes(dates[i])))
            case .string: cols.append(TableColumn(name: name, data: ColumnBuilder.strings(strings[i])))
            }
        }
        return try TableData(columns: cols)
    }

    /// Phân tích ngày/giờ MySQL (`YYYY-MM-DD` hoặc `YYYY-MM-DD HH:MM:SS[.ffffff]`) thành số ngày OLE Automation (epoch 1899-12-30).
    static func parseMySQLDate(_ raw: String) -> Double? {
        let trimmed = raw.trimmingCharacters(in: .whitespaces)
        guard trimmed.count >= 10, !trimmed.hasPrefix("0000-00-00") else { return nil }
        let parts = trimmed.split(separator: " ", maxSplits: 1)
        let dParts = parts[0].split(separator: "-").compactMap { Int($0) }
        guard dParts.count == 3 else { return nil }
        var comps = DateComponents()
        comps.calendar = Calendar(identifier: .gregorian)
        comps.timeZone = TimeZone(secondsFromGMT: 0)
        comps.year = dParts[0]
        comps.month = dParts[1]
        comps.day = dParts[2]
        if parts.count == 2 {
            let tMain = parts[1].split(separator: ".")[0]
            let tParts = tMain.split(separator: ":").compactMap { Int($0) }
            if tParts.count >= 2 {
                comps.hour = tParts[0]
                comps.minute = tParts[1]
                comps.second = tParts.count >= 3 ? tParts[2] : 0
            }
        }
        guard let date = comps.date else { return nil }
        // OLE Automation epoch: 1899-12-30T00:00:00Z = -2209161600s từ 1970-01-01
        return (date.timeIntervalSince1970 + 2_209_161_600.0) / 86_400.0
    }
}
