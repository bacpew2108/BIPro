// Phase K6-02..04: Quản lý nguồn dữ liệu, nguồn gần đây và tuỳ chọn Combine Files
// (REA `DataSourceExtractor` `ev_f4efbfe7a6a12728`, `FolderFormula` `ev_d93c0408ce8d591a`, `CombineBinariesDataImporterBehavior` `ev_49f9c57948c5cf5b`).
// Không bao giờ lưu mật khẩu trong DTO nguồn hay lịch sử gần đây — mọi thông tin đăng nhập đi qua `CredentialVault`.

import Connectors
import Foundation
import MEngine

public enum QuerySourceLocation: Sendable, Hashable {
    case file(path: String)
    case folder(path: String)
    case database(server: String, database: String)

    public var displayText: String {
        switch self {
        case .file(let path), .folder(let path):
            return path
        case .database(let server, let database):
            return database.isEmpty ? server : "\(server) / \(database)"
        }
    }

    public var canonicalKey: String {
        switch self {
        case .file(let path): "file|\(path)"
        case .folder(let path): "folder|\(path)"
        case .database(let server, let database): "db|\(server.lowercased())|\(database.lowercased())"
        }
    }
}

public struct QueryDataSource: Identifiable, Sendable, Equatable {
    public let id: String
    public let kind: SourceKind
    public let location: QuerySourceLocation
    public let queryNames: [String]

    public init(id: String, kind: SourceKind, location: QuerySourceLocation, queryNames: [String]) {
        self.id = id
        self.kind = kind
        self.location = location
        self.queryNames = queryNames
    }
}

public struct RecentQuerySource: Identifiable, Sendable, Equatable {
    public let id: String
    public let kind: SourceKind
    public let location: QuerySourceLocation
    public let lastUsed: Date

    public init(id: String, kind: SourceKind, location: QuerySourceLocation, lastUsed: Date) {
        self.id = id
        self.kind = kind
        self.location = location
        self.lastUsed = lastUsed
    }
}

public enum CombineFileFormat: Sendable, Equatable {
    case csv
    case excel(itemName: String, itemKind: SourceItemKind)
}

public struct CombineFilesOptions: Sendable, Equatable {
    public var contentColumn: String
    public var sampleFileName: String?
    public var format: CombineFileFormat
    public var skipFilesWithErrors: Bool

    public init(
        contentColumn: String = "Content",
        sampleFileName: String? = nil,
        format: CombineFileFormat,
        skipFilesWithErrors: Bool = false
    ) {
        self.contentColumn = contentColumn
        self.sampleFileName = sampleFileName
        self.format = format
        self.skipFilesWithErrors = skipFilesWithErrors
    }
}

/// Trích xuất và viết lại địa chỉ nguồn trong mã M của các truy vấn (K6-02).
enum QuerySourceInspector {
    struct ExtractedSource: Equatable {
        let kind: SourceKind
        let location: QuerySourceLocation

        var id: String { "\(kind.rawValue)|\(location.canonicalKey)" }
    }

    /// Quét tất cả bước của một truy vấn để tìm mọi nguồn dữ liệu tham chiếu.
    static func extractSources(from query: QueryModel) -> [ExtractedSource] {
        var found: [ExtractedSource] = []
        var seen = Set<String>()
        func add(_ kind: SourceKind, _ location: QuerySourceLocation) {
            let item = ExtractedSource(kind: kind, location: location)
            if seen.insert(item.id).inserted { found.append(item) }
        }

        let fullSource = query.steps.map(\.expression).joined(separator: "\n")

        // 1. Folder.Files("...")
        for path in captureFirstStringArg(in: fullSource, functionName: "Folder.Files") {
            add(.folder, .folder(path: path))
        }

        // 2. File.Contents("...") — xác định loại nguồn từ hàm bao quanh hoặc đuôi tệp
        for path in captureFirstStringArg(in: fullSource, functionName: "File.Contents") {
            let kind = inferFileKind(path: path, fullSource: fullSource)
            add(kind, .file(path: path))
        }

        // 3. Odbc.DataSource("...Database=...") (SQLite)
        for conn in captureFirstStringArg(in: fullSource, functionName: "Odbc.DataSource") {
            let props = SQLiteODBC.properties(conn)
            if let dbPath = props["database"] ?? props["data source"], !dbPath.isEmpty {
                add(.sqlite, .file(path: dbPath))
            }
        }

        // 4. PostgreSQL.Database / MySQL.Database / Sql.Database / Web.Contents
        for (server, db) in captureTwoStringArgs(in: fullSource, functionName: "PostgreSQL.Database") {
            add(.postgres, .database(server: server, database: db))
        }
        for (server, db) in captureTwoStringArgs(in: fullSource, functionName: "MySQL.Database") {
            add(.mysql, .database(server: server, database: db))
        }
        for (server, db) in captureTwoStringArgs(in: fullSource, functionName: "Sql.Database") {
            add(.sqlServer, .database(server: server, database: db))
        }
        for url in captureFirstStringArg(in: fullSource, functionName: "Web.Contents") {
            add(.web, .file(path: url))
        }
        for url in captureFirstStringArg(in: fullSource, functionName: "OData.Feed") {
            add(.odata, .file(path: url))
        }

        return found
    }

    /// Gom danh sách nguồn dữ liệu duy nhất trên mọi truy vấn của editor.
    static func aggregateSources(from queries: [QueryModel]) -> [QueryDataSource] {
        var order: [String] = []
        var meta: [String: (kind: SourceKind, location: QuerySourceLocation, queries: [String])] = [:]
        for query in queries {
            for src in extractSources(from: query) {
                if meta[src.id] == nil {
                    order.append(src.id)
                    meta[src.id] = (src.kind, src.location, [query.name])
                } else if !(meta[src.id]?.queries.contains(query.name) ?? false) {
                    meta[src.id]?.queries.append(query.name)
                }
            }
        }
        return order.compactMap { id in
            guard let item = meta[id] else { return nil }
            return QueryDataSource(id: id, kind: item.kind, location: item.location, queryNames: item.queries)
        }
    }

    /// Viết lại địa chỉ nguồn cũ thành mới trong một biểu thức M. Trả về `(newExpression, didChange)`.
    static func rewrite(
        expression: String,
        kind: SourceKind,
        from oldLocation: QuerySourceLocation,
        to newLocation: QuerySourceLocation
    ) -> (String, Bool) {
        switch (kind, oldLocation, newLocation) {
        case (.folder, .folder(let oldPath), .folder(let newPath)):
            return replaceStringArg(in: expression, functionName: "Folder.Files", oldValue: oldPath, newValue: newPath)
        case (.sqlite, .file(let oldPath), .file(let newPath)):
            return replaceSQLiteDatabasePath(in: expression, oldPath: oldPath, newPath: newPath)
        case (.postgres, .database(let oldServer, let oldDB), .database(let newServer, let newDB)):
            return replacePostgresArgs(in: expression, oldServer: oldServer, oldDB: oldDB, newServer: newServer, newDB: newDB)
        case (.web, .file(let oldURL), .file(let newURL)):
            return replaceStringArg(in: expression, functionName: "Web.Contents", oldValue: oldURL, newValue: newURL)
        case (.odata, .file(let oldURL), .file(let newURL)):
            return replaceStringArg(in: expression, functionName: "OData.Feed", oldValue: oldURL, newValue: newURL)
        case (_, .file(let oldPath), .file(let newPath)):
            return replaceStringArg(in: expression, functionName: "File.Contents", oldValue: oldPath, newValue: newPath)
        default:
            return (expression, false)
        }
    }

    private static func inferFileKind(path: String, fullSource: String) -> SourceKind {
        let lower = path.lowercased()
        if lower.hasSuffix(".xlsx") || lower.hasSuffix(".xlsm") || lower.hasSuffix(".xls") { return .excel }
        if lower.hasSuffix(".csv") || lower.hasSuffix(".tsv") || lower.hasSuffix(".txt") { return .csv }
        if lower.hasSuffix(".json") { return .json }
        if lower.hasSuffix(".parquet") { return .parquet }
        if lower.hasSuffix(".sqlite") || lower.hasSuffix(".db") || lower.hasSuffix(".sqlite3") { return .sqlite }
        if fullSource.contains("Excel.Workbook") { return .excel }
        if fullSource.contains("Json.Document") { return .json }
        if fullSource.contains("Parquet.Document") { return .parquet }
        return .csv
    }

    private static func captureFirstStringArg(in source: String, functionName: String) -> [String] {
        let escapedFn = NSRegularExpression.escapedPattern(for: functionName)
        let pattern = "\(escapedFn)\\s*\\(\\s*\"((?:[^\"]|\"\")*)\""
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        let ns = source as NSString
        return regex.matches(in: source, range: NSRange(location: 0, length: ns.length)).compactMap { match in
            guard match.numberOfRanges >= 2 else { return nil }
            let raw = ns.substring(with: match.range(at: 1))
            return unescapeMString(raw)
        }
    }

    private static func captureTwoStringArgs(in source: String, functionName: String) -> [(String, String)] {
        let escapedFn = NSRegularExpression.escapedPattern(for: functionName)
        let pattern = "\(escapedFn)\\s*\\(\\s*\"((?:[^\"]|\"\")*)\"\\s*,\\s*\"((?:[^\"]|\"\")*)\""
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        let ns = source as NSString
        return regex.matches(in: source, range: NSRange(location: 0, length: ns.length)).compactMap { match in
            guard match.numberOfRanges >= 3 else { return nil }
            return (unescapeMString(ns.substring(with: match.range(at: 1))),
                    unescapeMString(ns.substring(with: match.range(at: 2))))
        }
    }

    private static func replaceStringArg(
        in expression: String,
        functionName: String,
        oldValue: String,
        newValue: String
    ) -> (String, Bool) {
        let escapedFn = NSRegularExpression.escapedPattern(for: functionName)
        let pattern = "(\(escapedFn)\\s*\\(\\s*)\"((?:[^\"]|\"\")*)\""
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return (expression, false) }
        let ns = expression as NSString
        let matches = regex.matches(in: expression, range: NSRange(location: 0, length: ns.length))
        var result = expression
        var changed = false
        for match in matches.reversed() {
            guard match.numberOfRanges >= 3 else { continue }
            let raw = ns.substring(with: match.range(at: 2))
            guard unescapeMString(raw) == oldValue else { continue }
            let replacement = StepFactory.quote(newValue)
            let quoteRange = NSRange(location: match.range(at: 2).location - 1, length: match.range(at: 2).length + 2)
            if let swiftRange = Range(quoteRange, in: result) {
                result.replaceSubrange(swiftRange, with: replacement)
                changed = true
            }
        }
        return (result, changed)
    }

    private static func replaceSQLiteDatabasePath(in expression: String, oldPath: String, newPath: String) -> (String, Bool) {
        let pattern = "(Odbc\\.DataSource\\s*\\(\\s*)\"((?:[^\"]|\"\")*)\""
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return (expression, false) }
        let ns = expression as NSString
        let matches = regex.matches(in: expression, range: NSRange(location: 0, length: ns.length))
        var result = expression
        var changed = false
        for match in matches.reversed() {
            guard match.numberOfRanges >= 3 else { continue }
            let raw = ns.substring(with: match.range(at: 2))
            let unescaped = unescapeMString(raw)
            guard unescaped.contains(oldPath) else { continue }
            let updatedConn = unescaped.replacingOccurrences(of: oldPath, with: newPath)
            let replacement = StepFactory.quote(updatedConn)
            let quoteRange = NSRange(location: match.range(at: 2).location - 1, length: match.range(at: 2).length + 2)
            if let swiftRange = Range(quoteRange, in: result) {
                result.replaceSubrange(swiftRange, with: replacement)
                changed = true
            }
        }
        return (result, changed)
    }

    private static func replacePostgresArgs(
        in expression: String,
        oldServer: String,
        oldDB: String,
        newServer: String,
        newDB: String
    ) -> (String, Bool) {
        let pattern = "(PostgreSQL\\.Database\\s*\\(\\s*)\"((?:[^\"]|\"\")*)\"(\\s*,\\s*)\"((?:[^\"]|\"\")*)\""
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return (expression, false) }
        let ns = expression as NSString
        let matches = regex.matches(in: expression, range: NSRange(location: 0, length: ns.length))
        var result = expression
        var changed = false
        for match in matches.reversed() {
            guard match.numberOfRanges >= 5 else { continue }
            let srv = unescapeMString(ns.substring(with: match.range(at: 2)))
            let db = unescapeMString(ns.substring(with: match.range(at: 4)))
            guard srv.caseInsensitiveCompare(oldServer) == .orderedSame,
                  db.caseInsensitiveCompare(oldDB) == .orderedSame else { continue }
            let prefix = ns.substring(with: match.range(at: 1))
            let sep = ns.substring(with: match.range(at: 3))
            let replacement = "\(prefix)\(StepFactory.quote(newServer))\(sep)\(StepFactory.quote(newDB))"
            if let swiftRange = Range(match.range, in: result) {
                result.replaceSubrange(swiftRange, with: replacement)
                changed = true
            }
        }
        return (result, changed)
    }

    private static func unescapeMString(_ raw: String) -> String {
        raw.replacingOccurrences(of: "\"\"", with: "\"")
    }
}
