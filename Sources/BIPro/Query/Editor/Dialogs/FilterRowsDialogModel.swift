import ColumnStore
import Foundation
import MEngine

enum FilterRowsMode: Equatable, Sendable {
    case basic
    case advanced
}

struct FilterRowsColumnMeta: Identifiable, Equatable, Sendable {
    var id: String { name }
    let name: String
    let daxType: DAXType
    let sourceType: MSourceType?
    let suggestions: [String]
}

struct FilterClauseRow: Identifiable, Equatable, Sendable {
    let id: UUID
    var join: FilterJoin
    var column: String
    /// Trong Basic, dòng 2 có thể để `nil` để chỉ lọc theo 1 điều kiện.
    var op: FilterOperator?
    var valueText: String
    /// Tên tham số Power Query nếu dòng chọn so sánh với Parameter thay vì giá trị tĩnh.
    var parameterName: String? = nil
    /// Đơn vị của `is in the next`, `is in the previous`.
    var unit: DateUnit = .day
    /// Lựa chọn của `is in year`….
    var period: DatePeriod = .previous

    init(id: UUID = UUID(), join: FilterJoin = .and, column: String, op: FilterOperator?, valueText: String = "", parameterName: String? = nil) {
        self.id = id
        self.join = join
        self.column = column
        self.op = op
        self.valueText = valueText
        self.parameterName = parameterName
    }
}

/// Model test được cho hộp thoại Filter Rows (K2-B09): chế độ Basic và Advanced (cột + And/Or từng dòng).
struct FilterRowsDialogModel: Equatable, Sendable {
    let primaryColumn: String
    let columns: [FilterRowsColumnMeta]
    let parameterNames: [String]
    let alwaysAllowParameters: Bool
    var mode: FilterRowsMode
    var basicJoin: FilterJoin
    var rows: [FilterClauseRow]

    var showParameterPicker: Bool {
        alwaysAllowParameters || !parameterNames.isEmpty
    }

    init(
        primaryColumn: String,
        columns: [FilterRowsColumnMeta],
        initialOperator: FilterOperator? = nil,
        secondOperator: FilterOperator? = nil,
        initialMode: FilterRowsMode = .basic,
        parameterNames: [String] = [],
        alwaysAllowParameters: Bool = false
    ) {
        self.primaryColumn = primaryColumn
        self.columns = columns
        self.parameterNames = parameterNames
        self.alwaysAllowParameters = alwaysAllowParameters
        self.mode = initialMode
        self.basicJoin = .and

        let primaryMeta = Self.columnMeta(named: primaryColumn, in: columns)
        let validOps = Self.operators(for: primaryMeta?.daxType ?? .string, sourceType: primaryMeta?.sourceType)
        let firstOp = initialOperator.flatMap { validOps.contains($0) ? $0 : nil } ?? validOps.first ?? .equals
        let secondOp = secondOperator.flatMap { validOps.contains($0) ? $0 : nil }

        if initialMode == .basic {
            self.rows = [
                FilterClauseRow(join: .and, column: primaryColumn, op: firstOp, valueText: ""),
                FilterClauseRow(join: .and, column: primaryColumn, op: secondOp, valueText: ""),
            ]
        } else {
            var initialRows = [FilterClauseRow(join: .and, column: primaryColumn, op: firstOp, valueText: "")]
            if let secondOp {
                initialRows.append(FilterClauseRow(join: .and, column: primaryColumn, op: secondOp, valueText: ""))
            }
            self.rows = initialRows
        }
    }

    /// Desktop làm mờ Advanced khi hộp đang dùng `is in the next`, `is in the previous`.
    var canSwitchToAdvanced: Bool {
        mode == .advanced || !rows.contains { $0.op?.takesCount == true }
    }

    /// Chế độ Basic chỉ cho phép tối đa 2 điều kiện cùng trên cột gốc (khớp quan sát W0: Basic mờ khi hỗn hợp).
    var canSwitchToBasic: Bool {
        rows.count <= 2 && rows.allSatisfy { $0.column == primaryColumn }
    }

    mutating func setMode(_ target: FilterRowsMode) {
        guard target != mode else { return }
        switch target {
        case .advanced:
            guard canSwitchToAdvanced else { return }
            if rows.count == 2 && rows[1].op == nil && rows[1].valueText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                rows.removeLast()
            } else if rows.count >= 2 {
                rows[1].join = basicJoin
                if rows[1].op == nil {
                    rows[1].op = defaultOperator(for: rows[1].column)
                }
            }
            if rows.isEmpty {
                rows = [FilterClauseRow(join: .and, column: primaryColumn, op: defaultOperator(for: primaryColumn))]
            }
            mode = .advanced
        case .basic:
            guard canSwitchToBasic else { return }
            if rows.isEmpty {
                rows = [
                    FilterClauseRow(join: .and, column: primaryColumn, op: defaultOperator(for: primaryColumn)),
                    FilterClauseRow(join: .and, column: primaryColumn, op: nil),
                ]
            } else if rows.count == 1 {
                rows.append(FilterClauseRow(join: .and, column: primaryColumn, op: nil))
            } else {
                basicJoin = rows[1].join
            }
            mode = .basic
        }
    }

    mutating func addClause() {
        let col = primaryColumn
        rows.append(FilterClauseRow(join: .and, column: col, op: defaultOperator(for: col), valueText: ""))
    }

    mutating func removeClause(at index: Int) {
        guard rows.indices.contains(index), rows.count > 1 else { return }
        rows.remove(at: index)
    }

    mutating func removeClause(id: UUID) {
        guard let idx = index(of: id) else { return }
        removeClause(at: idx)
    }

    mutating func moveClauseUp(at index: Int) {
        guard index > 0, rows.indices.contains(index) else { return }
        rows.swapAt(index, index - 1)
    }

    mutating func moveClauseUp(id: UUID) {
        guard let idx = index(of: id) else { return }
        moveClauseUp(at: idx)
    }

    mutating func moveClauseDown(at index: Int) {
        guard index + 1 < rows.count, rows.indices.contains(index) else { return }
        rows.swapAt(index, index + 1)
    }

    mutating func moveClauseDown(id: UUID) {
        guard let idx = index(of: id) else { return }
        moveClauseDown(at: idx)
    }

    mutating func setColumn(_ column: String, at index: Int) {
        guard rows.indices.contains(index) else { return }
        rows[index].column = column
        let allowed = rowOperators(for: column)
        if let currentOp = rows[index].op, !allowed.contains(currentOp) {
            rows[index].op = allowed.first ?? .equals
        }
    }

    mutating func setColumn(_ column: String, for id: UUID) {
        guard let idx = index(of: id) else { return }
        setColumn(column, at: idx)
    }

    mutating func setJoin(_ join: FilterJoin, for id: UUID) {
        guard let idx = index(of: id) else { return }
        rows[idx].join = join
    }

    mutating func setOperator(_ op: FilterOperator?, for id: UUID) {
        guard let idx = index(of: id) else { return }
        if rows[idx].op?.periodUnit != op?.periodUnit { rows[idx].period = .previous }
        rows[idx].op = op
    }

    mutating func setUnit(_ unit: DateUnit, for id: UUID) {
        guard let idx = index(of: id) else { return }
        rows[idx].unit = unit
    }

    mutating func setPeriod(_ period: DatePeriod, for id: UUID) {
        guard let idx = index(of: id) else { return }
        rows[idx].period = period
    }

    mutating func setValueText(_ text: String, for id: UUID) {
        guard let idx = index(of: id) else { return }
        rows[idx].valueText = text
    }

    mutating func setParameterName(_ name: String?, for id: UUID) {
        guard let idx = index(of: id) else { return }
        rows[idx].parameterName = name
    }

    func row(id: UUID) -> FilterClauseRow? {
        rows.first { $0.id == id }
    }

    func index(of id: UUID) -> Int? {
        rows.firstIndex { $0.id == id }
    }

    func meta(for columnName: String) -> FilterRowsColumnMeta? {
        Self.columnMeta(named: columnName, in: columns)
    }

    func operators(for columnName: String) -> [FilterOperator] {
        let colMeta = meta(for: columnName)
        return Self.operators(for: colMeta?.daxType ?? .string, sourceType: colMeta?.sourceType)
    }

    /// Toán tử chọn được ở một dòng. [SUY ĐOÁN] Advanced không có `is in the next/previous` vì không có ô đơn vị (chưa xem Desktop).
    func rowOperators(for columnName: String) -> [FilterOperator] {
        operators(for: columnName).filter { mode == .basic || !$0.takesCount }
    }

    func defaultOperator(for columnName: String) -> FilterOperator {
        operators(for: columnName).first ?? .equals
    }

    func operatorTitle(_ op: FilterOperator, for columnName: String) -> Bilingual {
        let colMeta = meta(for: columnName)
        let isTemporal = (colMeta?.daxType == .dateTime && colMeta?.sourceType != .time) || colMeta?.sourceType == .dateTimeZone
        func b(_ vi: String, _ en: String) -> Bilingual { Bilingual(vi: vi, en: en) }
        switch op {
        case .equals: return b("bằng", "equals")
        case .notEquals: return b("không bằng", "does not equal")
        case .greaterThan:
            return isTemporal ? b("sau", "is after") : b("lớn hơn", "is greater than")
        case .greaterThanOrEqual:
            return isTemporal ? b("sau hoặc bằng", "is after or equal to") : b("lớn hơn hoặc bằng", "is greater than or equal to")
        case .lessThan:
            return isTemporal ? b("trước", "is before") : b("nhỏ hơn", "is less than")
        case .lessThanOrEqual:
            return isTemporal ? b("trước hoặc bằng", "is before or equal to") : b("nhỏ hơn hoặc bằng", "is less than or equal to")
        case .beginsWith: return b("bắt đầu bằng", "begins with")
        case .notBeginsWith: return b("không bắt đầu bằng", "does not begin with")
        case .endsWith: return b("kết thúc bằng", "ends with")
        case .notEndsWith: return b("không kết thúc bằng", "does not end with")
        case .contains: return b("chứa", "contains")
        case .notContains: return b("không chứa", "does not contain")
        case .isInNext: return b("trong khoảng tới", "is in the next")
        case .isInPrevious: return b("trong khoảng trước", "is in the previous")
        case .isEarliest: return b("sớm nhất", "is earliest")
        case .isLatest: return b("muộn nhất", "is latest")
        case .isNotEarliest: return b("không phải sớm nhất", "is not earliest")
        case .isNotLatest: return b("không phải muộn nhất", "is not latest")
        case .isInYear, .isInQuarter, .isInMonth, .isInWeek, .isInDay, .isInHour, .isInMinute, .isInSecond:
            return op.periodUnit?.operatorTitle ?? b("", "")
        }
    }

    func valuePlaceholder(for columnName: String) -> String {
        guard let meta = meta(for: columnName) else { return biN("Nhập giá trị", "Enter a value") }
        switch meta.sourceType {
        case .time: return "HH:mm:ss"
        case .duration: return "d.hh:mm:ss"
        case .dateTimeZone: return "yyyy-MM-ddTHH:mm:ss+07:00"
        default: break
        }
        switch meta.daxType {
        case .dateTime:
            return meta.sourceType == .date ? "yyyy-MM-dd" : "yyyy-MM-dd HH:mm:ss"
        case .integer, .double, .currency:
            return biN("Nhập số", "Enter a number")
        case .boolean:
            return "true / false"
        case .string:
            return biN("Nhập chuỗi", "Enter a value")
        }
    }

    /// Lý do dữ liệu đang nhập không hợp lệ (nếu có) để hiển thị cho người dùng.
    var validationError: String? {
        buildResult().error
    }

    func buildCommand() -> StepCommand? {
        buildResult().command
    }

    private func resolveClauseLiteral(_ row: FilterClauseRow, column: String, op: FilterOperator) -> MLiteral? {
        if op.extreme != nil || op.periodUnit != nil { return .null }
        if let param = row.parameterName {
            let trimmed = param.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? nil : .parameter(trimmed)
        }
        return parseLiteral(row.valueText, for: column, op: op)
    }

    private func buildResult() -> (command: StepCommand?, error: String?) {
        switch mode {
        case .basic:
            guard let first = rows.first, let op1 = first.op else {
                return (nil, biN("Chọn toán tử cho điều kiện thứ nhất.", "Select an operator for the first clause."))
            }
            guard let val1 = resolveClauseLiteral(first, column: primaryColumn, op: op1) else {
                return (nil, first.parameterName != nil
                        ? biN("Chọn tham số cho điều kiện thứ nhất.", "Select a parameter for the first clause.")
                        : invalidValueMessage(for: primaryColumn, raw: first.valueText, op: op1))
            }
            var clauses: [FilterClause] = [FilterClause(op: op1, value: val1, unit: first.unit, period: first.period)]

            if rows.count >= 2 {
                let second = rows[1]
                let hasSecondText = !second.valueText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    || !(second.parameterName ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                if let op2 = second.op {
                    guard let val2 = resolveClauseLiteral(second, column: primaryColumn, op: op2) else {
                        return (nil, second.parameterName != nil
                                ? biN("Chọn tham số cho điều kiện thứ hai.", "Select a parameter for the second clause.")
                                : invalidValueMessage(for: primaryColumn, raw: second.valueText, op: op2))
                    }
                    clauses.append(FilterClause(op: op2, value: val2, unit: second.unit, period: second.period))
                } else if hasSecondText {
                    return (nil, biN("Chọn toán tử cho điều kiện thứ hai.", "Select an operator for the second clause."))
                }
            }
            return (.filterRows(column: primaryColumn, clauses: clauses, join: basicJoin), nil)

        case .advanced:
            guard !rows.isEmpty else {
                return (nil, biN("Cần ít nhất một điều kiện lọc.", "At least one filter clause is required."))
            }
            var clauses: [FilterClause] = []
            clauses.reserveCapacity(rows.count)
            for (idx, row) in rows.enumerated() {
                guard let op = row.op else {
                    return (nil, biN("Dòng \(idx + 1): chưa chọn toán tử.", "Clause \(idx + 1): select an operator."))
                }
                guard let val = resolveClauseLiteral(row, column: row.column, op: op) else {
                    return (nil, row.parameterName != nil
                            ? biN("Dòng \(idx + 1): chưa chọn tham số.", "Clause \(idx + 1): select a parameter.")
                            : invalidValueMessage(for: row.column, raw: row.valueText, op: op))
                }
                clauses.append(FilterClause(
                    op: op,
                    value: val,
                    column: row.column,
                    join: idx == 0 ? nil : row.join,
                    unit: row.unit,
                    period: row.period
                ))
            }
            return (.filterRows(column: primaryColumn, clauses: clauses, join: .and), nil)
        }
    }

    func parseLiteral(_ raw: String, for columnName: String, op: FilterOperator) -> MLiteral? {
        let meta = meta(for: columnName)
        let daxType = meta?.daxType ?? .string
        let sourceType = meta?.sourceType
        let dateOnly = sourceType == .date
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)

        // Lọc tương đối: số kỳ nguyên dương ([SUY ĐOÁN] Desktop nhận 0 hay số âm không); sớm nhất, muộn nhất và `is in …` không có ô giá trị.
        if op.takesCount {
            guard let count = Int32(trimmed), count > 0 else { return nil }
            return .number(Double(count))
        }
        if op.extreme != nil || op.periodUnit != nil { return .null }

        if let sourceType, [.time, .duration, .dateTimeZone].contains(sourceType) {
            guard !trimmed.isEmpty else { return nil }
            if (trimmed == "(null)" || trimmed.lowercased() == "null") && (op == .equals || op == .notEquals) {
                return .null
            }
            return Self.temporalLiteral(trimmed, sourceType: sourceType)
        }

        switch daxType {
        case .string:
            if trimmed == "(null)" && (op == .equals || op == .notEquals) {
                return .null
            }
            return .text(raw)
        case .integer, .double, .currency:
            guard !trimmed.isEmpty else { return nil }
            if (trimmed == "(null)" || trimmed.lowercased() == "null") && (op == .equals || op == .notEquals) {
                return .null
            }
            guard let number = Double(trimmed), number.isFinite else { return nil }
            return .number(number)
        case .boolean:
            guard !trimmed.isEmpty else { return nil }
            switch trimmed.lowercased() {
            case "true": return .logical(true)
            case "false": return .logical(false)
            case "null", "(null)": return (op == .equals || op == .notEquals) ? .null : nil
            default: return nil
            }
        case .dateTime:
            guard !trimmed.isEmpty else { return nil }
            if (trimmed == "(null)" || trimmed.lowercased() == "null") && (op == .equals || op == .notEquals) {
                return .null
            }
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.timeZone = TimeZone(secondsFromGMT: 0)
            let formats = dateOnly
                ? ["yyyy-MM-dd", "M/d/yyyy", "MM/dd/yyyy"]
                : ["yyyy-MM-dd", "yyyy-MM-dd HH:mm:ss", "yyyy-MM-dd'T'HH:mm:ss", "M/d/yyyy", "M/d/yyyy H:mm:ss"]
            for format in formats {
                formatter.dateFormat = format
                if let date = formatter.date(from: trimmed) {
                    let serial = date.timeIntervalSince1970 / 86_400.0 + 25_569.0
                    return MLiteral(.dateTime(serial), sourceType: sourceType)
                }
            }
            return nil
        }
    }

    /// Giá trị Time, Duration, DateTimeZone từ chữ lưới hiển thị hoặc chữ người dùng nhập; Replace Values và Replace Errors dùng chung.
    static func temporalLiteral(_ text: String, sourceType: MSourceType) -> MLiteral? {
        switch sourceType {
        case .time:
            return parseTimeInput(text).flatMap { MLiteral(.dateTime($0), sourceType: .time) }
        case .duration:
            return parseDurationDays(text).flatMap { MLiteral(.double($0), sourceType: .duration) }
        case .dateTimeZone:
            return MLiteral(.string(text), sourceType: .dateTimeZone)
        default:
            return nil
        }
    }

    /// Giờ dạng 24 giờ, hoặc 12 giờ kèm AM/PM như Desktop nhận (V-10).
    private static func parseTimeInput(_ text: String) -> Double? {
        let suffix = text.suffix(2).uppercased()
        guard suffix == "AM" || suffix == "PM" else { return parseTimeSerial(text) }
        let clock = text.dropLast(2).trimmingCharacters(in: .whitespaces)
        guard let colon = clock.firstIndex(of: ":"), let hour = Int(clock[..<colon]), (1...12).contains(hour) else { return nil }
        return parseTimeSerial("\(hour % 12 + (suffix == "PM" ? 12 : 0))\(clock[colon...])")
    }

    private static func parseTimeSerial(_ text: String) -> Double? {
        let fields = text.split(separator: ":", omittingEmptySubsequences: false)
        guard (2...3).contains(fields.count),
              let hour = Int(fields[0]), (0..<24).contains(hour),
              let minute = Int(fields[1]), (0..<60).contains(minute) else { return nil }
        var second = 0.0
        if fields.count == 3 {
            let token = fields[2]
            guard !token.isEmpty, token.allSatisfy({ $0.isASCII && ($0.isNumber || $0 == ".") }),
                  let parsed = Double(token), (0..<60).contains(parsed) else { return nil }
            second = parsed
        }
        return (Double(hour * 3600 + minute * 60) + second) / 86_400.0
    }

    private static func parseDurationDays(_ text: String) -> Double? {
        let negative = text.hasPrefix("-")
        let body = negative || text.hasPrefix("+") ? text.dropFirst() : text[...]
        guard body.filter({ $0 == ":" }).count == 2, let colon = body.firstIndex(of: ":") else { return nil }
        let leading = body[..<colon].split(separator: ".", omittingEmptySubsequences: false)
        if leading.count == 1, let fraction = parseTimeSerial(String(body)) {
            return negative ? -fraction : fraction
        }
        guard leading.count == 2, let days = Int(leading[0]), days >= 0,
              let fraction = parseTimeSerial(String(leading[1]) + body[colon...]) else { return nil }
        let magnitude = Double(days) + fraction
        return negative ? -magnitude : magnitude
    }

    private func invalidValueMessage(for columnName: String, raw: String, op: FilterOperator) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if op.takesCount { return biN("Nhập số nguyên dương.", "Enter a positive whole number.") }
        if trimmed.isEmpty {
            return biN("Nhập giá trị lọc cho cột “\(columnName)”.", "Enter a filter value for “\(columnName)”.")
        }
        let colMeta = meta(for: columnName)
        switch colMeta?.sourceType {
        case .time:
            return biN("Giá trị “\(trimmed)” không đúng định dạng giờ (HH:mm:ss) cho cột “\(columnName)”.",
                       "“\(trimmed)” is not a valid time (HH:mm:ss) for column “\(columnName)”.")
        case .duration:
            return biN("Giá trị “\(trimmed)” không đúng định dạng khoảng thời gian (d.hh:mm:ss) cho cột “\(columnName)”.",
                       "“\(trimmed)” is not a valid duration (d.hh:mm:ss) for column “\(columnName)”.")
        case .dateTimeZone:
            return biN("Giá trị “\(trimmed)” không đúng định dạng ngày giờ kèm múi giờ cho cột “\(columnName)”.",
                       "“\(trimmed)” is not a valid date/time/timezone for column “\(columnName)”.")
        default:
            break
        }
        let daxType = colMeta?.daxType ?? .string
        switch daxType {
        case .integer, .double, .currency:
            return biN("Giá trị “\(trimmed)” không phải số hợp lệ cho cột “\(columnName)”.",
                       "“\(trimmed)” is not a valid number for column “\(columnName)”.")
        case .dateTime:
            return biN("Giá trị “\(trimmed)” không đúng định dạng ngày (yyyy-MM-dd) cho cột “\(columnName)”.",
                       "“\(trimmed)” is not a valid date (yyyy-MM-dd) for column “\(columnName)”.")
        case .boolean:
            return biN("Nhập true hoặc false cho cột “\(columnName)”.", "Enter true or false for column “\(columnName)”.")
        case .string:
            return biN("Giá trị không hợp lệ cho cột “\(columnName)”.", "Invalid value for column “\(columnName)”.")
        }
    }

    static func operators(for daxType: DAXType, sourceType: MSourceType? = nil) -> [FilterOperator] {
        let effectiveType: DAXType = switch sourceType {
        case .dateTimeZone: .dateTime
        case .time, .duration: .double
        default: daxType
        }
        let comparisons = comparisonOperators(for: effectiveType)
        let extremes: [FilterOperator] = [.isEarliest, .isLatest, .isNotEarliest, .isNotLatest]
        if sourceType == .time { return comparisons + extremes }
        guard effectiveType == .dateTime else { return comparisons }
        let periods: [FilterOperator] = [.isInYear, .isInQuarter, .isInMonth, .isInWeek, .isInDay, .isInHour, .isInMinute, .isInSecond]
        return comparisons + [.isInNext, .isInPrevious] + extremes + periods
    }

    private static func comparisonOperators(for effectiveType: DAXType) -> [FilterOperator] {
        switch effectiveType {
        case .string:
            return [.equals, .notEquals, .beginsWith, .notBeginsWith, .endsWith, .notEndsWith, .contains, .notContains]
        case .integer, .double, .currency:
            return [.equals, .notEquals, .greaterThan, .greaterThanOrEqual, .lessThan, .lessThanOrEqual]
        case .dateTime:
            return [.equals, .notEquals, .lessThan, .lessThanOrEqual, .greaterThan, .greaterThanOrEqual]
        case .boolean:
            return [.equals, .notEquals]
        }
    }

    private static func columnMeta(named name: String, in columns: [FilterRowsColumnMeta]) -> FilterRowsColumnMeta? {
        columns.first { $0.name == name }
    }
}
