// Phase P Hướng A (P1-01): Bộ dịch SQL Query Folding thuần Swift cho 4 dialect (PostgreSQL, MySQL, SQL Server T-SQL, SQLite).
// Tái sử dụng trực tiếp cho cả Power Query "View Native Query" và DirectQueryRouter (P2-02).
import Foundation

public enum SQLDialect: String, Sendable, Equatable, CaseIterable, Codable {
    case postgres
    case mysql
    case sqlServer
    case sqlite

    public func quoteIdentifier(_ ident: String) -> String {
        switch self {
        case .postgres, .sqlite:
            let escaped = ident.replacingOccurrences(of: "\"", with: "\"\"")
            return "\"\(escaped)\""
        case .mysql:
            let escaped = ident.replacingOccurrences(of: "`", with: "``")
            return "`\(escaped)`"
        case .sqlServer:
            let escaped = ident.replacingOccurrences(of: "]", with: "]]")
            return "[\(escaped)]"
        }
    }

    public func quoteString(_ value: String) -> String {
        let escaped = value.replacingOccurrences(of: "'", with: "''")
        return self == .sqlServer ? "N'\(escaped)'" : "'\(escaped)'"
    }

    public func tableReference(schema: String?, table: String) -> String {
        if let schema, !schema.isEmpty, self != .sqlite {
            return "\(quoteIdentifier(schema)).\(quoteIdentifier(table))"
        }
        return quoteIdentifier(table)
    }
}

public enum SQLValue: Sendable, Equatable {
    case null
    case int(Int64)
    case double(Double)
    case bool(Bool)
    case string(String)
    case isoDateTime(String)

    public func render(for dialect: SQLDialect) -> String {
        switch self {
        case .null:
            return "NULL"
        case .int(let i):
            return String(i)
        case .double(let d):
            guard d.isFinite else { return "NULL" }
            return d.rounded() == d && abs(d) < 1e15 ? String(Int64(d)) : String(d)
        case .bool(let b):
            switch dialect {
            case .postgres: return b ? "TRUE" : "FALSE"
            case .mysql, .sqlServer, .sqlite: return b ? "1" : "0"
            }
        case .string(let s):
            return dialect.quoteString(s)
        case .isoDateTime(let iso):
            return dialect.quoteString(iso)
        }
    }
}

public enum SQLFilterOp: String, Sendable, Equatable {
    case eq = "="
    case ne = "<>"
    case lt = "<"
    case lte = "<="
    case gt = ">"
    case gte = ">="
    case isNull = "IS NULL"
    case isNotNull = "IS NOT NULL"
    case contains
    case startsWith
    case endsWith
    case inList
}

public indirect enum SQLFilterExpr: Sendable, Equatable {
    case compare(column: String, op: SQLFilterOp, value: SQLValue)
    case inValues(column: String, values: [SQLValue])
    case and([SQLFilterExpr])
    case or([SQLFilterExpr])
    case not(SQLFilterExpr)

    public func render(for dialect: SQLDialect) -> String {
        switch self {
        case .compare(let col, let op, let val):
            let qCol = dialect.quoteIdentifier(col)
            switch op {
            case .isNull:
                return "\(qCol) IS NULL"
            case .isNotNull:
                return "\(qCol) IS NOT NULL"
            case .contains:
                let s = extractString(val)
                return "\(qCol) LIKE \(dialect.quoteString("%\(escapeLike(s))%"))"
            case .startsWith:
                let s = extractString(val)
                return "\(qCol) LIKE \(dialect.quoteString("\(escapeLike(s))%"))"
            case .endsWith:
                let s = extractString(val)
                return "\(qCol) LIKE \(dialect.quoteString("%\(escapeLike(s))"))"
            case .inList:
                return "\(qCol) IN (\(val.render(for: dialect)))"
            default:
                if val == .null {
                    return op == .ne ? "\(qCol) IS NOT NULL" : "\(qCol) IS NULL"
                }
                return "\(qCol) \(op.rawValue) \(val.render(for: dialect))"
            }
        case .inValues(let col, let vals):
            if vals.isEmpty { return "1 = 0" }
            let list = vals.map { $0.render(for: dialect) }.joined(separator: ", ")
            return "\(dialect.quoteIdentifier(col)) IN (\(list))"
        case .and(let parts):
            let rendered = parts.map { "(\($0.render(for: dialect)))" }
            return rendered.isEmpty ? "1 = 1" : rendered.joined(separator: " AND ")
        case .or(let parts):
            let rendered = parts.map { "(\($0.render(for: dialect)))" }
            return rendered.isEmpty ? "1 = 0" : rendered.joined(separator: " OR ")
        case .not(let inner):
            return "NOT (\(inner.render(for: dialect)))"
        }
    }

    private func extractString(_ v: SQLValue) -> String {
        if case .string(let s) = v { return s }
        return ""
    }

    private func escapeLike(_ s: String) -> String {
        s.replacingOccurrences(of: "%", with: "\\%")
            .replacingOccurrences(of: "_", with: "\\_")
    }
}

public enum SQLAggregateKind: String, Sendable, Equatable {
    case sum = "SUM"
    case avg = "AVG"
    case min = "MIN"
    case max = "MAX"
    case count = "COUNT"
    case countDistinct = "COUNT_DISTINCT"
}

public struct SQLAggregateSpec: Sendable, Equatable {
    public var alias: String
    public var column: String?
    public var kind: SQLAggregateKind

    public init(alias: String, column: String?, kind: SQLAggregateKind) {
        self.alias = alias
        self.column = column
        self.kind = kind
    }

    public func render(for dialect: SQLDialect) -> String {
        let qAlias = dialect.quoteIdentifier(alias)
        switch kind {
        case .count:
            if let column, !column.isEmpty {
                return "COUNT(\(dialect.quoteIdentifier(column))) AS \(qAlias)"
            }
            return "COUNT(*) AS \(qAlias)"
        case .countDistinct:
            let col = column.map { dialect.quoteIdentifier($0) } ?? "*"
            return "COUNT(DISTINCT \(col)) AS \(qAlias)"
        default:
            let col = column.map { dialect.quoteIdentifier($0) } ?? "*"
            return "\(kind.rawValue)(\(col)) AS \(qAlias)"
        }
    }
}

public struct SQLSortSpec: Sendable, Equatable {
    public var column: String
    public var ascending: Bool

    public init(column: String, ascending: Bool = true) {
        self.column = column
        self.ascending = ascending
    }
}

public struct SQLSelectPlan: Sendable, Equatable {
    public var dialect: SQLDialect
    public var schema: String?
    public var table: String
    /// Nếu `nil`, chọn `*` (hoặc `groupBy` + `aggregates`).
    public var selectedColumns: [String]?
    /// Bản đồ đổi tên `[cộtNguồn: tênMới]`.
    public var renames: [String: String]
    public var isDistinct: Bool
    public var filters: [SQLFilterExpr]
    public var groupBy: [String]
    public var aggregates: [SQLAggregateSpec]
    public var orderBy: [SQLSortSpec]
    public var limit: Int?

    public init(
        dialect: SQLDialect,
        schema: String? = nil,
        table: String,
        selectedColumns: [String]? = nil,
        renames: [String: String] = [:],
        isDistinct: Bool = false,
        filters: [SQLFilterExpr] = [],
        groupBy: [String] = [],
        aggregates: [SQLAggregateSpec] = [],
        orderBy: [SQLSortSpec] = [],
        limit: Int? = nil
    ) {
        self.dialect = dialect
        self.schema = schema
        self.table = table
        self.selectedColumns = selectedColumns
        self.renames = renames
        self.isDistinct = isDistinct
        self.filters = filters
        self.groupBy = groupBy
        self.aggregates = aggregates
        self.orderBy = orderBy
        self.limit = limit
    }

    public func renderSQL() -> String {
        var selectClause = "SELECT"
        if isDistinct { selectClause += " DISTINCT" }
        if dialect == .sqlServer, let limit, limit >= 0 {
            selectClause += " TOP (\(limit))"
        }

        let projectionList: String
        if !groupBy.isEmpty || !aggregates.isEmpty {
            var parts: [String] = groupBy.map { col in
                if let alias = renames[col], alias != col {
                    return "\(dialect.quoteIdentifier(col)) AS \(dialect.quoteIdentifier(alias))"
                }
                return dialect.quoteIdentifier(col)
            }
            parts.append(contentsOf: aggregates.map { $0.render(for: dialect) })
            projectionList = parts.joined(separator: ", ")
        } else if let cols = selectedColumns, !cols.isEmpty {
            projectionList = cols.map { col in
                if let alias = renames[col], alias != col {
                    return "\(dialect.quoteIdentifier(col)) AS \(dialect.quoteIdentifier(alias))"
                }
                return dialect.quoteIdentifier(col)
            }.joined(separator: ", ")
        } else {
            projectionList = "*"
        }

        var lines: [String] = [
            "\(selectClause) \(projectionList)",
            "FROM \(dialect.tableReference(schema: schema, table: table))",
        ]

        if !filters.isEmpty {
            let combined = filters.count == 1 ? filters[0].render(for: dialect) : SQLFilterExpr.and(filters).render(for: dialect)
            lines.append("WHERE \(combined)")
        }

        if !groupBy.isEmpty {
            let gb = groupBy.map { dialect.quoteIdentifier($0) }.joined(separator: ", ")
            lines.append("GROUP BY \(gb)")
        }

        if !orderBy.isEmpty {
            let ord = orderBy.map { "\(dialect.quoteIdentifier($0.column)) \($0.ascending ? "ASC" : "DESC")" }.joined(separator: ", ")
            lines.append("ORDER BY \(ord)")
        }

        if dialect != .sqlServer, let limit, limit >= 0 {
            lines.append("LIMIT \(limit)")
        }

        return lines.joined(separator: "\n")
    }
}

public struct SQLStepFoldingStatus: Sendable, Equatable, Identifiable {
    public var id: Int { stepIndex }
    public let stepIndex: Int
    public let stepName: String
    public let isFolded: Bool
    public let nativeSQL: String?
    public let reason: String?

    public init(stepIndex: Int, stepName: String, isFolded: Bool, nativeSQL: String?, reason: String? = nil) {
        self.stepIndex = stepIndex
        self.stepName = stepName
        self.isFolded = isFolded
        self.nativeSQL = nativeSQL
        self.reason = reason
    }
}

public struct SQLFoldingAnalysis: Sendable, Equatable {
    public let dialect: SQLDialect
    public let finalPlan: SQLSelectPlan
    public let foldedStepCount: Int
    public let statuses: [SQLStepFoldingStatus]

    public var nativeSQL: String { finalPlan.renderSQL() }
}

public enum SQLFoldingEngine {
    /// Phân tích chuỗi bước Power Query `(name, expression)` và tính chính xác ranh giới SQL Folding.
    /// Trả `nil` nếu truy vấn không bắt đầu từ nguồn SQL hỗ trợ folding.
    public static func analyze(steps: [(name: String, expression: String)]) -> SQLFoldingAnalysis? {
        guard !steps.isEmpty else { return nil }
        guard let dialect = detectDialect(in: steps[0].expression) else { return nil }

        // Tìm bước Navigation xác định (schema, table)
        var plan: SQLSelectPlan? = nil
        var statuses: [SQLStepFoldingStatus] = []
        var broken = false
        var foldedCount = 0

        for (idx, step) in steps.enumerated() {
            let expr = step.expression.trimmingCharacters(in: .whitespacesAndNewlines)
            if idx == 0 {
                // Nếu Source là Value.NativeQuery(..., "sql", ...) thì coi bước 0 đã fold nguyên câu gốc
                statuses.append(SQLStepFoldingStatus(stepIndex: idx, stepName: step.name, isFolded: true, nativeSQL: nil, reason: nil))
                foldedCount = 1
                continue
            }

            if plan == nil {
                // Bước Navigation tìm bảng
                if let nav = parseNavigation(expr: expr, dialect: dialect) {
                    if let table = nav.table {
                        let p = SQLSelectPlan(dialect: dialect, schema: nav.schema, table: table)
                        plan = p
                        statuses.append(SQLStepFoldingStatus(stepIndex: idx, stepName: step.name, isFolded: true, nativeSQL: p.renderSQL(), reason: nil))
                        foldedCount = idx + 1
                    } else {
                        // Bước trung gian `main_Database` của SQLite ODBC
                        statuses.append(SQLStepFoldingStatus(stepIndex: idx, stepName: step.name, isFolded: true, nativeSQL: nil, reason: nil))
                        foldedCount = idx + 1
                    }
                    continue
                } else {
                    return nil
                }
            }

            if broken {
                statuses.append(SQLStepFoldingStatus(stepIndex: idx, stepName: step.name, isFolded: false, nativeSQL: nil, reason: "Bước trước đó đã dừng Query Folding"))
                continue
            }

            guard var current = plan else { return nil }
            if applyStep(expr: expr, to: &current) {
                plan = current
                foldedCount = idx + 1
                statuses.append(SQLStepFoldingStatus(stepIndex: idx, stepName: step.name, isFolded: true, nativeSQL: current.renderSQL(), reason: nil))
            } else {
                broken = true
                statuses.append(SQLStepFoldingStatus(stepIndex: idx, stepName: step.name, isFolded: false, nativeSQL: nil, reason: "Phép biến đổi không hỗ trợ đẩy xuống SQL"))
            }
        }

        guard let finalPlan = plan else { return nil }
        return SQLFoldingAnalysis(dialect: dialect, finalPlan: finalPlan, foldedStepCount: foldedCount, statuses: statuses)
    }

    private static func detectDialect(in sourceExpr: String) -> SQLDialect? {
        if sourceExpr.contains("PostgreSQL.Database") { return .postgres }
        if sourceExpr.contains("MySQL.Database") { return .mysql }
        if sourceExpr.contains("Sql.Database") { return .sqlServer }
        if sourceExpr.contains("Odbc.DataSource") { return .sqlite }
        return nil
    }

    private static func parseNavigation(expr: String, dialect: SQLDialect) -> (schema: String?, table: String?)? {
        // Dạng 1: Source{[Schema="public",Item="sales"]}[Data]
        if let schema = extractAssignedString(in: expr, key: "Schema"),
           let item = extractAssignedString(in: expr, key: "Item") {
            return (schema, item)
        }
        // Dạng 2 (SQLite ODBC): Source{[Name="main",Kind="Database"]}[Data] hoặc main_Database{[Name="Sales",Kind="Table"]}[Data]
        if let name = extractAssignedString(in: expr, key: "Name"),
           let kind = extractAssignedString(in: expr, key: "Kind") {
            if kind.lowercased() == "database" {
                return (name, nil)
            }
            return (nil, name)
        }
        return nil
    }

    private static func applyStep(expr: String, to plan: inout SQLSelectPlan) -> Bool {
        if expr.hasPrefix("Table.SelectColumns(") {
            let cols = extractQuotedList(in: expr)
            guard !cols.isEmpty else { return false }
            // Không fold sau khi đã GROUP BY nếu cột chọn không nằm trong danh sách
            plan.selectedColumns = cols
            return true
        }
        if expr.hasPrefix("Table.RemoveColumns(") {
            let removed = Set(extractQuotedList(in: expr))
            guard !removed.isEmpty, let existing = plan.selectedColumns else { return false }
            let remaining = existing.filter { !removed.contains($0) }
            guard !remaining.isEmpty else { return false }
            plan.selectedColumns = remaining
            return true
        }
        if expr.hasPrefix("Table.RenameColumns(") {
            let pairs = extractStringPairs(in: expr)
            guard !pairs.isEmpty else { return false }
            for (oldName, newName) in pairs {
                plan.renames[oldName] = newName
            }
            return true
        }
        if expr.hasPrefix("Table.Distinct(") {
            plan.isDistinct = true
            return true
        }
        if expr.hasPrefix("Table.FirstN(") {
            if let n = extractTrailingInt(in: expr), n >= 0 {
                plan.limit = plan.limit.map { min($0, n) } ?? n
                return true
            }
            return false
        }
        if expr.hasPrefix("Table.Sort(") {
            let specs = extractSortSpecs(in: expr)
            guard !specs.isEmpty else { return false }
            plan.orderBy = specs
            return true
        }
        if expr.hasPrefix("Table.SelectRows(") {
            guard plan.groupBy.isEmpty else { return false }
            if let filter = parseSelectRowsCondition(in: expr) {
                plan.filters.append(filter)
                return true
            }
            return false
        }
        if expr.hasPrefix("Table.Group(") {
            guard plan.groupBy.isEmpty else { return false }
            if let (keys, aggs) = parseGroupStep(in: expr) {
                plan.groupBy = keys
                plan.aggregates = aggs
                plan.selectedColumns = nil
                return true
            }
            return false
        }
        return false
    }

    // MARK: - Parsers cho biểu thức M chuẩn từ StepFactory

    private static func extractAssignedString(in text: String, key: String) -> String? {
        let pattern = #"\b"# + NSRegularExpression.escapedPattern(for: key) + #"\s*=\s*"((?:[^"]|"")*)""#
        guard let re = try? NSRegularExpression(pattern: pattern),
              let match = re.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              let range = Range(match.range(at: 1), in: text) else { return nil }
        return String(text[range]).replacingOccurrences(of: "\"\"", with: "\"")
    }

    private static func extractQuotedList(in text: String) -> [String] {
        guard let braceStart = text.firstIndex(of: "{"),
              let braceEnd = text[braceStart...].firstIndex(of: "}") else { return [] }
        let inner = String(text[text.index(after: braceStart)..<braceEnd])
        return matchAllStrings(in: inner)
    }

    private static func extractStringPairs(in text: String) -> [(String, String)] {
        let pattern = #"\{\s*"((?:[^"]|"")*)"\s*,\s*"((?:[^"]|"")*)"\s*\}"#
        guard let re = try? NSRegularExpression(pattern: pattern) else { return [] }
        let matches = re.matches(in: text, range: NSRange(text.startIndex..., in: text))
        return matches.compactMap { m in
            guard let r1 = Range(m.range(at: 1), in: text),
                  let r2 = Range(m.range(at: 2), in: text) else { return nil }
            let a = String(text[r1]).replacingOccurrences(of: "\"\"", with: "\"")
            let b = String(text[r2]).replacingOccurrences(of: "\"\"", with: "\"")
            return (a, b)
        }
    }

    private static func extractTrailingInt(in text: String) -> Int? {
        let pattern = #",\s*(\d+)\s*\)"#
        guard let re = try? NSRegularExpression(pattern: pattern),
              let m = re.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              let r = Range(m.range(at: 1), in: text) else { return nil }
        return Int(text[r])
    }

    private static func extractSortSpecs(in text: String) -> [SQLSortSpec] {
        let pattern = #"\{\s*"((?:[^"]|"")*)"\s*,\s*Order\.(Ascending|Descending)\s*\}"#
        guard let re = try? NSRegularExpression(pattern: pattern) else { return [] }
        return re.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap { m in
            guard let r1 = Range(m.range(at: 1), in: text),
                  let r2 = Range(m.range(at: 2), in: text) else { return nil }
            let col = String(text[r1]).replacingOccurrences(of: "\"\"", with: "\"")
            let asc = text[r2] == "Ascending"
            return SQLSortSpec(column: col, ascending: asc)
        }
    }

    private static func parseSelectRowsCondition(in expr: String) -> SQLFilterExpr? {
        guard let eachRange = expr.range(of: "each ") else { return nil }
        var body = String(expr[eachRange.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
        if body.hasSuffix(")") { body.removeLast() }
        body = body.trimmingCharacters(in: .whitespacesAndNewlines)
        return parseLogicalExpr(body)
    }

    private static func parseLogicalExpr(_ raw: String) -> SQLFilterExpr? {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        while s.hasPrefix("(") && s.hasSuffix(")") && isBalancedParens(String(s.dropFirst().dropLast())) {
            s = String(s.dropFirst().dropLast()).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        // Tách top-level ` or ` trước rồi ` and `
        let orParts = splitTopLevel(s, keyword: " or ")
        if orParts.count > 1 {
            let parsed = orParts.compactMap(parseLogicalExpr)
            return parsed.count == orParts.count ? .or(parsed) : nil
        }
        let andParts = splitTopLevel(s, keyword: " and ")
        if andParts.count > 1 {
            let parsed = andParts.compactMap(parseLogicalExpr)
            return parsed.count == andParts.count ? .and(parsed) : nil
        }
        if s.hasPrefix("not ") {
            guard let inner = parseLogicalExpr(String(s.dropFirst(4))) else { return nil }
            return .not(inner)
        }
        // Text.Contains / Text.StartsWith / Text.EndsWith
        for (fn, op) in [("Text.Contains(", SQLFilterOp.contains), ("Text.StartsWith(", SQLFilterOp.startsWith), ("Text.EndsWith(", SQLFilterOp.endsWith)] {
            if s.hasPrefix(fn) && s.hasSuffix(")") {
                let inner = String(s.dropFirst(fn.count).dropLast())
                if let col = extractBracketColumn(in: inner),
                   let needle = matchAllStrings(in: inner).first {
                    return .compare(column: col, op: op, value: .string(needle))
                }
            }
        }
        // Phép so sánh nhị phân `[Col] op literal`
        let pattern = #"^\s*\[([^\]]+)\]\s*(<>|<=|>=|=|<|>)\s*(.+?)\s*$"#
        guard let re = try? NSRegularExpression(pattern: pattern),
              let m = re.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)),
              let cR = Range(m.range(at: 1), in: s),
              let oR = Range(m.range(at: 2), in: s),
              let vR = Range(m.range(at: 3), in: s) else { return nil }
        let col = String(s[cR])
        let opStr = String(s[oR])
        let valStr = String(s[vR]).trimmingCharacters(in: .whitespacesAndNewlines)
        guard let op = SQLFilterOp(rawValue: opStr),
              let val = parseMLiteral(valStr) else { return nil }
        return .compare(column: col, op: op, value: val)
    }

    private static func parseMLiteral(_ raw: String) -> SQLValue? {
        if raw == "null" { return .null }
        if raw == "true" { return .bool(true) }
        if raw == "false" { return .bool(false) }
        if raw.hasPrefix("\"") && raw.hasSuffix("\"") && raw.count >= 2 {
            let inner = String(raw.dropFirst().dropLast()).replacingOccurrences(of: "\"\"", with: "\"")
            return .string(inner)
        }
        if raw.hasPrefix("#date(") && raw.hasSuffix(")") {
            let nums = raw.dropFirst(6).dropLast().split(separator: ",").compactMap { Int($0.trimmingCharacters(in: .whitespaces)) }
            if nums.count == 3 {
                return .isoDateTime(String(format: "%04d-%02d-%02d", nums[0], nums[1], nums[2]))
            }
        }
        if raw.hasPrefix("#datetime(") && raw.hasSuffix(")") {
            let nums = raw.dropFirst(10).dropLast().split(separator: ",").compactMap { Int($0.trimmingCharacters(in: .whitespaces)) }
            if nums.count >= 6 {
                return .isoDateTime(String(format: "%04d-%02d-%02dT%02d:%02d:%02d", nums[0], nums[1], nums[2], nums[3], nums[4], nums[5]))
            }
        }
        if let i = Int64(raw) { return .int(i) }
        if let d = Double(raw), d.isFinite { return .double(d) }
        return nil
    }

    private static func parseGroupStep(in expr: String) -> ([String], [SQLAggregateSpec])? {
        // Table.Group(Prev, {"ColA", "ColB"}, {{"Total", each List.Sum([Amount]), type number}, ...})
        let keys = extractQuotedList(in: expr)
        guard !keys.isEmpty else { return nil }
        let aggPattern = #"\{\s*"((?:[^"]|"")*)"\s*,\s*each\s+(List\.Sum|List\.Average|List\.Min|List\.Max|Table\.RowCount|Table\.RowCount\(Table\.Distinct)\s*\(([^)]*)\)"#
        guard let re = try? NSRegularExpression(pattern: aggPattern) else { return nil }
        let matches = re.matches(in: expr, range: NSRange(expr.startIndex..., in: expr))
        guard !matches.isEmpty else { return nil }
        var aggs: [SQLAggregateSpec] = []
        for m in matches {
            guard let aR = Range(m.range(at: 1), in: expr),
                  let fR = Range(m.range(at: 2), in: expr),
                  let argR = Range(m.range(at: 3), in: expr) else { continue }
            let alias = String(expr[aR]).replacingOccurrences(of: "\"\"", with: "\"")
            let fn = String(expr[fR])
            let arg = String(expr[argR])
            let col = extractBracketColumn(in: arg)
            let kind: SQLAggregateKind
            switch fn {
            case "List.Sum": kind = .sum
            case "List.Average": kind = .avg
            case "List.Min": kind = .min
            case "List.Max": kind = .max
            case "Table.RowCount": kind = .count
            default: kind = .countDistinct
            }
            aggs.append(SQLAggregateSpec(alias: alias, column: col, kind: kind))
        }
        return aggs.isEmpty ? nil : (keys, aggs)
    }

    private static func extractBracketColumn(in text: String) -> String? {
        guard let l = text.firstIndex(of: "["), let r = text[l...].firstIndex(of: "]") else { return nil }
        return String(text[text.index(after: l)..<r])
    }

    private static func matchAllStrings(in text: String) -> [String] {
        let pattern = #""((?:[^"]|"")*)""#
        guard let re = try? NSRegularExpression(pattern: pattern) else { return [] }
        return re.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap { m in
            guard let r = Range(m.range(at: 1), in: text) else { return nil }
            return String(text[r]).replacingOccurrences(of: "\"\"", with: "\"")
        }
    }

    private static func isBalancedParens(_ s: String) -> Bool {
        var depth = 0
        var inQuotes = false
        for ch in s {
            if ch == "\"" { inQuotes.toggle(); continue }
            if inQuotes { continue }
            if ch == "(" { depth += 1 }
            else if ch == ")" {
                depth -= 1
                if depth < 0 { return false }
            }
        }
        return depth == 0
    }

    private static func splitTopLevel(_ s: String, keyword: String) -> [String] {
        var parts: [String] = []
        var depth = 0
        var inQuotes = false
        var start = s.startIndex
        var i = s.startIndex
        while i < s.endIndex {
            let ch = s[i]
            if ch == "\"" { inQuotes.toggle() }
            else if !inQuotes {
                if ch == "(" { depth += 1 }
                else if ch == ")" { depth = max(0, depth - 1) }
                else if depth == 0 && s[i...].hasPrefix(keyword) {
                    parts.append(String(s[start..<i]))
                    i = s.index(i, offsetBy: keyword.count)
                    start = i
                    continue
                }
            }
            i = s.index(after: i)
        }
        parts.append(String(s[start..<s.endIndex]))
        return parts
    }
}
