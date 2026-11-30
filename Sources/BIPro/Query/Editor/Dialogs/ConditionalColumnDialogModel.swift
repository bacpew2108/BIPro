// Phase K5-01: logic thuần của hộp thoại Conditional Column (REA: AddConditionalColumnBuilder + AddConditionalColumnFormula).

import ColumnStore
import Foundation
import MEngine

public struct ConditionalColumnDialogModel: Sendable, Equatable {
    public enum OperandMode: String, Sendable, Equatable, CaseIterable {
        case value
        case column
    }

    public struct ClauseRow: Identifiable, Sendable, Equatable {
        public let id: UUID
        public var column: String
        public var op: FilterOperator
        public var compareMode: OperandMode
        public var compareText: String
        public var compareColumn: String
        public var outputMode: OperandMode
        public var outputText: String
        public var outputColumn: String

        public init(
            id: UUID = UUID(),
            column: String,
            op: FilterOperator = .equals,
            compareMode: OperandMode = .value,
            compareText: String = "",
            compareColumn: String = "",
            outputMode: OperandMode = .value,
            outputText: String = "",
            outputColumn: String = ""
        ) {
            self.id = id
            self.column = column
            self.op = op
            self.compareMode = compareMode
            self.compareText = compareText
            self.compareColumn = compareColumn
            self.outputMode = outputMode
            self.outputText = outputText
            self.outputColumn = outputColumn
        }
    }

    public static let supportedOperators: [FilterOperator] = [
        .equals, .notEquals, .beginsWith, .notBeginsWith, .endsWith, .notEndsWith,
        .contains, .notContains, .greaterThan, .greaterThanOrEqual, .lessThan, .lessThanOrEqual,
    ]

    public var columnName: String
    public var availableColumns: [String]
    public var columnTypes: [String: DAXType]
    public var clauses: [ClauseRow]
    public var otherwiseMode: OperandMode
    public var otherwiseText: String
    public var otherwiseColumn: String

    public init(
        columnName: String = "Custom",
        availableColumns: [String],
        columnTypes: [String: DAXType] = [:],
        clauses: [ClauseRow]? = nil,
        otherwiseMode: OperandMode = .value,
        otherwiseText: String = "",
        otherwiseColumn: String = ""
    ) {
        self.columnName = columnName
        self.availableColumns = availableColumns
        self.columnTypes = columnTypes
        let firstCol = availableColumns.first ?? ""
        self.clauses = clauses ?? [ClauseRow(column: firstCol, compareColumn: firstCol, outputColumn: firstCol)]
        self.otherwiseMode = otherwiseMode
        self.otherwiseText = otherwiseText
        self.otherwiseColumn = otherwiseColumn.isEmpty ? firstCol : otherwiseColumn
    }

    /// Khởi tạo điền sẵn từ `StepCommand.conditionalColumn` khi bấm bánh răng (K1-04).
    public init?(from command: StepCommand, availableColumns: [String], columnTypes: [String: DAXType] = [:]) {
        guard case .conditionalColumn(let name, let rawClauses, let otherwise) = command else { return nil }
        let firstCol = availableColumns.first ?? ""
        let rows = rawClauses.map { clause -> ClauseRow in
            let cmpMode: OperandMode
            let cmpText: String
            let cmpCol: String
            switch clause.compareTo {
            case .literal(let lit): cmpMode = .value; cmpText = Self.displayLiteral(lit); cmpCol = firstCol
            case .column(let c): cmpMode = .column; cmpText = ""; cmpCol = c
            }
            let outMode: OperandMode
            let outText: String
            let outCol: String
            switch clause.result {
            case .literal(let lit): outMode = .value; outText = Self.displayLiteral(lit); outCol = firstCol
            case .column(let c): outMode = .column; outText = ""; outCol = c
            }
            return ClauseRow(
                column: clause.column, op: clause.op,
                compareMode: cmpMode, compareText: cmpText, compareColumn: cmpCol,
                outputMode: outMode, outputText: outText, outputColumn: outCol
            )
        }
        let othMode: OperandMode
        let othText: String
        let othCol: String
        switch otherwise {
        case .literal(let lit): othMode = .value; othText = Self.displayLiteral(lit); othCol = firstCol
        case .column(let c): othMode = .column; othText = ""; othCol = c
        }
        self.init(
            columnName: name,
            availableColumns: availableColumns,
            columnTypes: columnTypes,
            clauses: rows,
            otherwiseMode: othMode,
            otherwiseText: othText,
            otherwiseColumn: othCol
        )
    }

    public mutating func addClause() {
        let firstCol = availableColumns.first ?? ""
        clauses.append(ClauseRow(column: firstCol, compareColumn: firstCol, outputColumn: firstCol))
    }

    public mutating func removeClause(at index: Int) {
        guard clauses.indices.contains(index), clauses.count > 1 else { return }
        clauses.remove(at: index)
    }

    public mutating func moveClauseUp(at index: Int) {
        guard index > 0 && index < clauses.count else { return }
        clauses.swapAt(index, index - 1)
    }

    public mutating func moveClauseDown(at index: Int) {
        guard index >= 0 && index + 1 < clauses.count else { return }
        clauses.swapAt(index, index + 1)
    }

    public var isValid: Bool {
        let trimmed = columnName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !clauses.isEmpty else { return false }
        for row in clauses {
            if row.column.isEmpty { return false }
            if row.compareMode == .column && row.compareColumn.isEmpty { return false }
            if row.outputMode == .column && row.outputColumn.isEmpty { return false }
        }
        if otherwiseMode == .column && otherwiseColumn.isEmpty { return false }
        return true
    }

    public func command() -> StepCommand? {
        guard isValid else { return nil }
        let name = columnName.trimmingCharacters(in: .whitespacesAndNewlines)
        let built = clauses.map { row -> ConditionalClause in
            let cmp: ConditionalOperand = row.compareMode == .column
                ? .column(row.compareColumn)
                : .literal(Self.parseLiteral(row.compareText, hintType: columnTypes[row.column]))
            let res: ConditionalOperand = row.outputMode == .column
                ? .column(row.outputColumn)
                : .literal(Self.parseOutputLiteral(row.outputText))
            return ConditionalClause(column: row.column, op: row.op, compareTo: cmp, result: res)
        }
        let otherwise: ConditionalOperand = otherwiseMode == .column
            ? .column(otherwiseColumn)
            : .literal(Self.parseOutputLiteral(otherwiseText))
        return .conditionalColumn(name: name, clauses: built, otherwise: otherwise)
    }

    private static func parseLiteral(_ raw: String, hintType: DAXType?) -> MLiteral {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty || trimmed.lowercased() == "null" { return .null }
        switch hintType {
        case .integer, .double, .currency:
            if let num = Double(trimmed) { return .number(num) }
        case .boolean:
            if trimmed.lowercased() == "true" { return .logical(true) }
            if trimmed.lowercased() == "false" { return .logical(false) }
        default:
            break
        }
        return .text(raw)
    }

    private static func parseOutputLiteral(_ raw: String) -> MLiteral {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty || trimmed.lowercased() == "null" { return .null }
        if trimmed.lowercased() == "true" { return .logical(true) }
        if trimmed.lowercased() == "false" { return .logical(false) }
        if let num = Double(trimmed), num.isFinite { return .number(num) }
        return .text(raw)
    }

    private static func displayLiteral(_ lit: MLiteral) -> String {
        switch lit {
        case .null: return ""
        case .logical(let b): return b ? "true" : "false"
        case .number(let d): return d == d.rounded() && abs(d) < 1e15 ? String(Int64(d)) : String(d)
        case .text(let s): return s
        default: return ""
        }
    }

    @MainActor
    public static func operatorTitle(_ op: FilterOperator) -> String {
        switch op {
        case .equals: bi("bằng", "equals")
        case .notEquals: bi("khác", "does not equal")
        case .beginsWith: bi("bắt đầu bằng", "begins with")
        case .notBeginsWith: bi("không bắt đầu bằng", "does not begin with")
        case .endsWith: bi("kết thúc bằng", "ends with")
        case .notEndsWith: bi("không kết thúc bằng", "does not end with")
        case .contains: bi("chứa", "contains")
        case .notContains: bi("không chứa", "does not contain")
        case .greaterThan: bi("lớn hơn", "is greater than")
        case .greaterThanOrEqual: bi("lớn hơn hoặc bằng", "is greater than or equal to")
        case .lessThan: bi("nhỏ hơn", "is less than")
        case .lessThanOrEqual: bi("nhỏ hơn hoặc bằng", "is less than or equal to")
        default: op.rawValue
        }
    }
}
