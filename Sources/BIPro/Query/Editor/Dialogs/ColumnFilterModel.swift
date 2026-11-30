import ColumnStore
import Foundation
import MEngine
import Observation

/// Trạng thái đầy đủ của danh sách giá trị trong hộp lọc cột (K2-B08).
/// Phân biệt rõ preview chưa đủ hàng (cho phép Load more) với giới hạn 1.000 giá trị phân biệt (khớp Desktop).
enum ColumnFilterCompleteness: Equatable, Sendable {
    case complete
    case previewMayBeIncomplete
    case distinctLimitReached(limit: Int)
}

struct ColumnFilterOption: Identifiable, Equatable, Sendable {
    let id: Int
    let label: String
    let literal: MLiteral
    let count: Int?
}

enum ColumnFilterSelectAllState: Equatable, Sendable {
    case all
    case some
    case none
}

extension ColumnFilterOperatorMenuEntry {
    /// Lệnh chạy ngay; `nil` thì mục mở hộp Filter Rows.
    func command(for column: String) -> StepCommand? {
        if let clause { return .filterRows(column: column, clauses: [clause], join: .and) }
        return extreme.map { .filterExtreme(column: column, latest: $0.latest, excludes: $0.excludes) }
    }
}

struct ColumnFilterOperatorMenuEntry: Identifiable, Equatable, Sendable {
    /// Is Earliest / Is Latest / Is Not …: chạy ngay, không mở hộp.
    struct Extreme: Equatable, Sendable {
        let latest: Bool
        let excludes: Bool
    }
    var extreme: Extreme? = nil
    /// Mục lọc tương đối (This Year, Quarter 2…): chạy ngay.
    var clause: FilterClause? = nil
    /// Menu con Year…Second.
    var children: [ColumnFilterOperatorMenuEntry] = []
    let id: String
    let title: Bilingual
    let initialOperator: FilterOperator
    let secondOperator: FilterOperator?
    let separatorBefore: Bool

    init(
        id: String,
        title: Bilingual,
        initialOperator: FilterOperator,
        secondOperator: FilterOperator? = nil,
        separatorBefore: Bool = false
    ) {
        self.id = id
        self.title = title
        self.initialOperator = initialOperator
        self.secondOperator = secondOperator
        self.separatorBefore = separatorBefore
    }

    /// Cùng mục, có vạch ngăn phía trên.
    var separated: ColumnFilterOperatorMenuEntry {
        var copy = ColumnFilterOperatorMenuEntry(id: id, title: title, initialOperator: initialOperator,
                                                 secondOperator: secondOperator, separatorBefore: true)
        copy.extreme = extreme
        copy.clause = clause
        copy.children = children
        return copy
    }
}

/// Model test được cho hộp lọc ở mũi tên tiêu đề cột (K2-B08).
@MainActor
@Observable
final class ColumnFilterModel {
    nonisolated static let defaultDistinctLimit = 1000

    let columnName: String
    let daxType: DAXType
    let sourceType: MSourceType?
    let hasActiveSort: Bool
    let hasActiveFilter: Bool
    let canClearCurrentStep: Bool

    /// Bước lọc mà OK sẽ sửa tại chỗ (V-1).
    struct RewrittenStep: Equatable, Sendable {
        let queryID: UUID
        let index: Int
        let expression: String
        let filter: ValueListFilter
    }
    let rewrittenStep: RewrittenStep?
    /// `false` khi bước đang sửa là danh sách giá trị được giữ: giá trị chưa thấy không được tích, lệnh vẫn là danh sách giữ.
    private let selectsUnseenValues: Bool
    /// Các giá trị đang tích khi mở hộp; "Load more" đổi mã giá trị nên được tính lại cùng lúc.
    private var initialSelectedIDs: Set<Int>

    private(set) var options: [ColumnFilterOption]
    private(set) var selectedIDs: Set<Int>
    var searchText: String = ""
    private(set) var completeness: ColumnFilterCompleteness
    private(set) var hasLoadedMore: Bool = false
    private(set) var isLoadingMore: Bool = false
    private(set) var loadMoreError: String? = nil

    private let distinctLimit: Int
    private let loadMoreHandler: (@Sendable (String, Int) async -> DistinctValues?)?

    init(
        columnName: String,
        daxType: DAXType,
        sourceType: MSourceType? = nil,
        previewOptions: [ColumnFilterOption],
        previewRowCount: Int,
        hasColumnErrors: Bool = false,
        hasActiveSort: Bool = false,
        hasActiveFilter: Bool = false,
        canClearCurrentStep: Bool = false,
        distinctLimit: Int = ColumnFilterModel.defaultDistinctLimit,
        selectedIDs: Set<Int>? = nil,
        selectsUnseenValues: Bool = true,
        rewrittenStep: RewrittenStep? = nil,
        loadMoreHandler: (@Sendable (String, Int) async -> DistinctValues?)? = nil
    ) {
        self.columnName = columnName
        self.daxType = daxType
        self.sourceType = sourceType
        self.options = previewOptions
        self.selectedIDs = selectedIDs ?? Set(previewOptions.map(\.id))
        self.initialSelectedIDs = selectedIDs ?? Set(previewOptions.map(\.id))
        self.selectsUnseenValues = selectsUnseenValues
        self.rewrittenStep = rewrittenStep
        self.hasActiveSort = hasActiveSort
        self.hasActiveFilter = hasActiveFilter
        self.canClearCurrentStep = canClearCurrentStep
        self.distinctLimit = distinctLimit
        self.loadMoreHandler = loadMoreHandler

        if previewOptions.count >= distinctLimit {
            self.completeness = .distinctLimitReached(limit: distinctLimit)
        } else if previewRowCount >= distinctLimit || hasColumnErrors {
            self.completeness = .previewMayBeIncomplete
        } else {
            self.completeness = .complete
        }
    }

    /// Người dùng chưa đổi ô tích nào và không đang tìm.
    var isUnchanged: Bool { !isSearching && selectedIDs == initialSelectedIDs }

    var isSearching: Bool {
        !searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var visibleOptions: [ColumnFilterOption] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return options }
        return options.filter { $0.label.localizedCaseInsensitiveContains(query) }
    }

    var selectAllState: ColumnFilterSelectAllState {
        let visible = visibleOptions
        guard !visible.isEmpty else { return .none }
        let selectedVisible = visible.filter { selectedIDs.contains($0.id) }.count
        if selectedVisible == 0 { return .none }
        if selectedVisible == visible.count { return .all }
        return .some
    }

    func toggleOption(_ id: Int) {
        if selectedIDs.contains(id) {
            selectedIDs.remove(id)
        } else {
            selectedIDs.insert(id)
        }
    }

    func toggleSelectAll() {
        let visibleIDs = visibleOptions.map(\.id)
        // V-13: như Desktop, chỉ trạng thái chưa tích gì mới tích hết; trạng thái trung gian thì bỏ hết.
        if selectAllState == .none {
            for id in visibleIDs { selectedIDs.insert(id) }
        } else {
            for id in visibleIDs { selectedIDs.remove(id) }
        }
    }

    /// Tải danh sách giá trị phân biệt đầy đủ ngoài preview thông qua `QueryEditorState.distinctValues`.
    func loadMore() async {
        guard completeness == .previewMayBeIncomplete, !isLoadingMore else { return }
        guard let handler = loadMoreHandler else {
            loadMoreError = biN("Chưa tải thêm được danh sách giá trị đầy đủ.", "Unable to load additional values yet.")
            return
        }
        isLoadingMore = true
        loadMoreError = nil
        let loaded = await handler(columnName, distinctLimit)
        isLoadingMore = false

        guard let loaded else {
            loadMoreError = biN("Chưa tải thêm được danh sách giá trị đầy đủ.", "Unable to load additional values yet.")
            return
        }

        let uncheckedLiterals = Set(
            options.filter { !selectedIDs.contains($0.id) }.map { Self.literalKey($0.literal) }
        )
        let checkedLiterals = Set(
            options.filter { selectedIDs.contains($0.id) }.map { Self.literalKey($0.literal) }
        )
        let knownLiterals = Set(options.map { Self.literalKey($0.literal) })
        let existingCounts = Dictionary(
            options.compactMap { opt in opt.count.map { (Self.literalKey(opt.literal), $0) } },
            uniquingKeysWith: { first, _ in first }
        )
        var seen = Set<String>()
        var rawOptions: [ColumnFilterOption] = []

        for value in loaded.values {
            guard let literal = MLiteral(value, sourceType: sourceType) else { continue }
            let key = Self.literalKey(literal)
            guard seen.insert(key).inserted else { continue }
            let label = Self.displayLabel(for: value, sourceType: sourceType)
            rawOptions.append(ColumnFilterOption(id: rawOptions.count, label: label, literal: literal, count: existingCounts[key]))
        }

        // Giữ giá trị đã có mà danh sách tải thêm (tối đa 1.000) không gồm, như giá trị bộ lọc đang nêu.
        for option in options where seen.insert(Self.literalKey(option.literal)).inserted {
            rawOptions.append(ColumnFilterOption(id: rawOptions.count, label: option.label, literal: option.literal, count: option.count))
        }

        let sorted = Self.sortOptions(rawOptions)
        var newSelected = Set<Int>()
        for option in sorted {
            let key = Self.literalKey(option.literal)
            if selectsUnseenValues ? !uncheckedLiterals.contains(key) : checkedLiterals.contains(key) {
                newSelected.insert(option.id)
            }
        }

        let initialLiterals = Set(options.filter { initialSelectedIDs.contains($0.id) }.map { Self.literalKey($0.literal) })
        initialSelectedIDs = Set(sorted.filter {
            let key = Self.literalKey($0.literal)
            return knownLiterals.contains(key) ? initialLiterals.contains(key) : selectsUnseenValues
        }.map(\.id))
        options = sorted
        selectedIDs = newSelected
        hasLoadedMore = true
        if sorted.count >= distinctLimit || loaded.values.count >= distinctLimit {
            completeness = .distinctLimitReached(limit: distinctLimit)
        } else if !loaded.isComplete {
            completeness = .previewMayBeIncomplete
        } else {
            completeness = .complete
        }
    }

    /// Tạo lệnh M tương ứng khi bấm OK:
    /// - Đang tìm kiếm: `filterEquals` cho các kết quả khớp được chọn.
    /// - Không tìm kiếm: bỏ ít giá trị (số bỏ < số giữ) sinh `excludeValues`, ngược lại sinh `filterEquals`.
    /// - Chọn hết: trả `nil` (vô hiệu nút OK). Bỏ hết khi không tìm: bỏ mọi giá trị đang liệt kê (V-13).
    func buildCommand() -> StepCommand? {
        if isSearching {
            let chosen = visibleOptions.filter { selectedIDs.contains($0.id) }.map(\.literal)
            guard !chosen.isEmpty else { return nil }
            return .filterEquals(column: columnName, values: chosen)
        }

        let selected = options.filter { selectedIDs.contains($0.id) }.map(\.literal)
        let excluded = options.filter { !selectedIDs.contains($0.id) }.map(\.literal)
        if selected.isEmpty { return excluded.isEmpty ? nil : .excludeValues(column: columnName, values: excluded) }
        if let rewrittenStep {
            if excluded.isEmpty { return selectedIDs == initialSelectedIDs ? nil : .excludeValues(column: columnName, values: []) }
            // Cột đã có điều kiện trong bước giữ dạng của nó: đổi `<>` thành danh sách giữ sẽ đánh rơi giá trị chưa thấy.
            if rewrittenStep.filter.excludes(columnName) != nil {
                return selectsUnseenValues ? .excludeValues(column: columnName, values: excluded) : .filterEquals(column: columnName, values: selected)
            }
        }
        guard !excluded.isEmpty else { return nil }
        if excluded.count < selected.count {
            return .excludeValues(column: columnName, values: excluded)
        }
        return .filterEquals(column: columnName, values: selected)
    }

    static func displayLabel(for value: StoredValue, sourceType: MSourceType?) -> String {
        switch value {
        case .blank:
            return "(null)"
        case .string(""):
            return biN("(trống)", "(blank)")
        default:
            if let special = NavigatorFormat.sourceCell(value, sourceType) {
                return special
            }
            return NavigatorFormat.cell(value)
        }
    }

    static func previewOptions(from table: TableData, columnIndex: Int) -> (options: [ColumnFilterOption], hasErrors: Bool) {
        let sourceType = table.columns[columnIndex].sourceType
        var counts: [StoredValue: Int] = [:]
        var ordered: [StoredValue] = []
        var hasErrors = false

        for row in 0..<table.rowCount {
            if table.error(row: row, column: columnIndex) != nil {
                hasErrors = true
                continue
            }
            let val = table.value(row: row, column: columnIndex)
            if counts[val] == nil { ordered.append(val) }
            counts[val, default: 0] += 1
        }

        var out: [ColumnFilterOption] = []
        for value in ordered {
            guard let literal = MLiteral(value, sourceType: sourceType), let count = counts[value] else { continue }
            let label = displayLabel(for: value, sourceType: sourceType)
            out.append(ColumnFilterOption(id: out.count, label: label, literal: literal, count: count))
        }
        return (sortOptions(out), hasErrors)
    }

    /// Thêm giá trị vào danh sách rồi xếp lại; mã giá trị được đánh lại.
    static func adding(_ extra: [ColumnFilterOption], to options: [ColumnFilterOption]) -> [ColumnFilterOption] {
        sortOptions((options + extra).enumerated().map { index, option in
            ColumnFilterOption(id: index, label: option.label, literal: option.literal, count: option.count)
        })
    }

    /// Xếp danh sách giá trị tăng dần theo kiểu cột như Desktop: `(null)` rồi `(blank)` ở đầu (B-F7).
    static func sortOptions(_ options: [ColumnFilterOption]) -> [ColumnFilterOption] {
        let sorted = options.sorted { lhs, rhs in
            compareOptions(lhs, rhs)
        }
        return sorted.enumerated().map { idx, opt in
            ColumnFilterOption(id: idx, label: opt.label, literal: opt.literal, count: opt.count)
        }
    }

    private static func compareOptions(_ lhs: ColumnFilterOption, _ rhs: ColumnFilterOption) -> Bool {
        let lRank = sortBucketRank(lhs.literal)
        let rRank = sortBucketRank(rhs.literal)
        if lRank != rRank { return lRank < rRank }

        switch (lhs.literal, rhs.literal) {
        case (.null, .null):
            return false
        case (.logical(let a), .logical(let b)):
            return !a && b
        case (.number(let a), .number(let b)):
            return a != b ? a < b : lhs.label < rhs.label
        case (.date(let a), .date(let b)),
             (.dateTime(let a), .dateTime(let b)),
             (.time(let a), .time(let b)),
             (.duration(let a), .duration(let b)):
            return a != b ? a < b : lhs.label < rhs.label
        case (.dateTimeZone(let s1, let o1), .dateTimeZone(let s2, let o2)):
            let utc1 = s1 - Double(o1) / 1440.0
            let utc2 = s2 - Double(o2) / 1440.0
            if utc1 != utc2 { return utc1 < utc2 }
            if o1 != o2 { return o1 < o2 }
            return s1 != s2 ? s1 < s2 : lhs.label < rhs.label
        case (.text(let a), .text(let b)):
            // V-5: so mã ký tự sau khi đổi sang chữ hoa; bằng nhau thì giữ thứ tự gặp. [SUY ĐOÁN] suy từ một mẫu trên Desktop.
            let left = ordinalKey(a), right = ordinalKey(b)
            return left == right ? lhs.id < rhs.id : left.lexicographicallyPrecedes(right)
        default:
            let lt = literalTypeRank(lhs.literal)
            let rt = literalTypeRank(rhs.literal)
            if lt != rt { return lt < rt }
            return lhs.label < rhs.label
        }
    }

    private static func ordinalKey(_ text: String) -> [UInt16] {
        text.unicodeScalars.flatMap { scalar -> [UInt16] in
            let upper = scalar.properties.uppercaseMapping
            return Array((upper.unicodeScalars.count == 1 ? upper : String(scalar)).utf16)
        }
    }

    private static func sortBucketRank(_ literal: MLiteral) -> Int {
        switch literal {
        case .null: 0
        case .text(""): 1
        default: 2
        }
    }

    private static func literalTypeRank(_ literal: MLiteral) -> Int {
        switch literal {
        case .null: 0
        case .logical: 1
        case .number: 2
        case .date: 3
        case .dateTime: 4
        case .time: 5
        case .duration: 6
        case .dateTimeZone: 7
        case .text: 8
        case .parameter: 9
        }
    }

    /// Kiểm tra xem bước đang chọn có phải bước sắp xếp hay lọc của riêng cột này không (khớp quan sát W0, B-F5).
    static func detectStepState(stepExpression: String?, columnName: String) -> (hasSort: Bool, hasFilter: Bool) {
        guard let expr = stepExpression?.trimmingCharacters(in: .whitespacesAndNewlines), !expr.isEmpty else {
            return (false, false)
        }
        let quotedCol = StepFactory.quote(columnName)
        let isSort = expr.hasPrefix("Table.Sort(") && expr.contains(quotedCol)
        let isFilter = expr.hasPrefix("Table.SelectRows(")
            && (expr.contains("[\(columnName)]") || expr.contains("[#\(quotedCol)]"))
        return (isSort, isFilter)
    }

    static func filterSubmenuTitle(for daxType: DAXType, sourceType: MSourceType? = nil) -> Bilingual {
        switch sourceType {
        case .time: return Bilingual(vi: "Bộ lọc giờ", en: "Time Filters")
        case .duration: return Bilingual(vi: "Bộ lọc khoảng thời gian", en: "Duration Filters")
        case .dateTimeZone: return Bilingual(vi: "Bộ lọc ngày giờ kèm múi giờ", en: "Date/Time/Timezone Filters")
        default: break
        }
        switch daxType {
        case .string: return Bilingual(vi: "Bộ lọc văn bản", en: "Text Filters")
        case .integer, .double, .currency: return Bilingual(vi: "Bộ lọc số", en: "Number Filters")
        case .dateTime: return Bilingual(vi: "Bộ lọc ngày", en: "Date Filters")
        case .boolean: return Bilingual(vi: "Bộ lọc Đúng-Sai", en: "Boolean Filters")
        }
    }

    static func filterSubmenuEntries(for daxType: DAXType, sourceType: MSourceType? = nil) -> [ColumnFilterOperatorMenuEntry] {
        // V-6, V-7: cột Time, ngày và ngày giờ của Desktop còn bốn mục sớm nhất, muộn nhất; cột ngày thêm lọc tương đối.
        let entries = operatorEntries(for: daxType, sourceType: sourceType)
        if sourceType == .time { return entries + extremeEntries }
        guard daxType == .dateTime || sourceType == .dateTimeZone else { return entries }
        func b(_ vi: String, _ en: String) -> Bilingual { Bilingual(vi: vi, en: en) }
        let relative = [
            ColumnFilterOperatorMenuEntry(id: "inNext", title: b("Trong khoảng tới…", "In the Next…"), initialOperator: .isInNext, separatorBefore: true),
            ColumnFilterOperatorMenuEntry(id: "inPrevious", title: b("Trong khoảng trước…", "In the Previous…"), initialOperator: .isInPrevious),
        ]
        let custom = ColumnFilterOperatorMenuEntry(id: "custom", title: b("Lọc tuỳ chỉnh…", "Custom Filter…"),
                                                   initialOperator: .equals, separatorBefore: true)
        return entries + relative + extremeEntries + periodEntries + [custom]
    }

    private static var periodEntries: [ColumnFilterOperatorMenuEntry] {
        let operators: [FilterOperator] = [.isInYear, .isInQuarter, .isInMonth, .isInWeek, .isInDay, .isInHour, .isInMinute, .isInSecond]
        return operators.enumerated().compactMap { index, op in
            guard let unit = op.periodUnit else { return nil }
            // Desktop xếp kỳ sau trước, kỳ trước sau; Year To Date và quý/tháng số đứng cuối.
            let choices = DatePeriod.choices(for: unit)
            let ordered = [.next, .current, .previous] + choices.dropFirst(3)
            var entry = ColumnFilterOperatorMenuEntry(id: unit.rawValue, title: unit.title, initialOperator: op, separatorBefore: index == 0)
            entry.children = ordered.enumerated().map { position, period in
                var child = ColumnFilterOperatorMenuEntry(id: "\(unit.rawValue).\(position)", title: period.title(for: unit), initialOperator: op)
                child.clause = FilterClause(op: op, period: period)
                if case .number(1) = period { child = child.separated }
                return child
            }
            return entry
        }
    }

    private static var extremeEntries: [ColumnFilterOperatorMenuEntry] {
        func entry(_ id: String, _ vi: String, _ en: String, latest: Bool, excludes: Bool, separator: Bool = false) -> ColumnFilterOperatorMenuEntry {
            var entry = ColumnFilterOperatorMenuEntry(id: id, title: Bilingual(vi: vi, en: en), initialOperator: .equals, separatorBefore: separator)
            entry.extreme = .init(latest: latest, excludes: excludes)
            return entry
        }
        return [entry("earliest", "Sớm nhất", "Is Earliest", latest: false, excludes: false, separator: true),
                entry("latest", "Muộn nhất", "Is Latest", latest: true, excludes: false),
                entry("notEarliest", "Không phải sớm nhất", "Is Not Earliest", latest: false, excludes: true, separator: true),
                entry("notLatest", "Không phải muộn nhất", "Is Not Latest", latest: true, excludes: true)]
    }

    private static func operatorEntries(for daxType: DAXType, sourceType: MSourceType?) -> [ColumnFilterOperatorMenuEntry] {
        func b(_ vi: String, _ en: String) -> Bilingual { Bilingual(vi: vi, en: en) }
        // V-6: Desktop dùng Greater Than / Less Than cho cột Time.
        let effectiveType: DAXType = switch sourceType {
        case .dateTimeZone: .dateTime
        case .time, .duration: .double
        default: daxType
        }
        switch effectiveType {
        case .string:
            return [
                ColumnFilterOperatorMenuEntry(id: "equals", title: b("Bằng…", "Equals…"), initialOperator: .equals),
                ColumnFilterOperatorMenuEntry(id: "notEquals", title: b("Không bằng…", "Does Not Equal…"), initialOperator: .notEquals),
                ColumnFilterOperatorMenuEntry(id: "beginsWith", title: b("Bắt đầu bằng…", "Begins With…"), initialOperator: .beginsWith, separatorBefore: true),
                ColumnFilterOperatorMenuEntry(id: "notBeginsWith", title: b("Không bắt đầu bằng…", "Does Not Begin With…"), initialOperator: .notBeginsWith),
                ColumnFilterOperatorMenuEntry(id: "endsWith", title: b("Kết thúc bằng…", "Ends With…"), initialOperator: .endsWith, separatorBefore: true),
                ColumnFilterOperatorMenuEntry(id: "notEndsWith", title: b("Không kết thúc bằng…", "Does Not End With…"), initialOperator: .notEndsWith),
                ColumnFilterOperatorMenuEntry(id: "contains", title: b("Chứa…", "Contains…"), initialOperator: .contains, separatorBefore: true),
                ColumnFilterOperatorMenuEntry(id: "notContains", title: b("Không chứa…", "Does Not Contain…"), initialOperator: .notContains),
            ]
        case .integer, .double, .currency:
            return [
                ColumnFilterOperatorMenuEntry(id: "equals", title: b("Bằng…", "Equals…"), initialOperator: .equals),
                ColumnFilterOperatorMenuEntry(id: "notEquals", title: b("Không bằng…", "Does Not Equal…"), initialOperator: .notEquals),
                ColumnFilterOperatorMenuEntry(id: "gt", title: b("Lớn hơn…", "Greater Than…"), initialOperator: .greaterThan, separatorBefore: true),
                ColumnFilterOperatorMenuEntry(id: "gte", title: b("Lớn hơn hoặc bằng…", "Greater Than Or Equal To…"), initialOperator: .greaterThanOrEqual),
                ColumnFilterOperatorMenuEntry(id: "lt", title: b("Nhỏ hơn…", "Less Than…"), initialOperator: .lessThan),
                ColumnFilterOperatorMenuEntry(id: "lte", title: b("Nhỏ hơn hoặc bằng…", "Less Than Or Equal To…"), initialOperator: .lessThanOrEqual),
                ColumnFilterOperatorMenuEntry(id: "between", title: b("Trong khoảng…", "Between…"), initialOperator: .greaterThanOrEqual, secondOperator: .lessThanOrEqual, separatorBefore: true),
            ]
        case .dateTime:
            return [
                ColumnFilterOperatorMenuEntry(id: "equals", title: b("Bằng…", "Equals…"), initialOperator: .equals),
                ColumnFilterOperatorMenuEntry(id: "before", title: b("Trước…", "Before…"), initialOperator: .lessThan, separatorBefore: true),
                ColumnFilterOperatorMenuEntry(id: "after", title: b("Sau…", "After…"), initialOperator: .greaterThan),
                ColumnFilterOperatorMenuEntry(id: "between", title: b("Trong khoảng…", "Between…"), initialOperator: .greaterThanOrEqual, secondOperator: .lessThanOrEqual),
            ]
        case .boolean:
            return [
                ColumnFilterOperatorMenuEntry(id: "equals", title: b("Bằng…", "Equals…"), initialOperator: .equals),
                ColumnFilterOperatorMenuEntry(id: "notEquals", title: b("Không bằng…", "Does Not Equal…"), initialOperator: .notEquals),
            ]
        }
    }

    private static func literalKey(_ literal: MLiteral) -> String {
        switch literal {
        case .null: return "null"
        case .logical(let b): return "bool:\(b)"
        case .number(let d): return "num:\(d.bitPattern)"
        case .text(let s): return "str:\(s)"
        case .date(let d): return "date:\(d.bitPattern)"
        case .dateTime(let d): return "dt:\(d.bitPattern)"
        case .time(let d): return "time:\(d.bitPattern)"
        case .duration(let d): return "duration:\(d.bitPattern)"
        case .dateTimeZone(let d, let offset): return "zone:\(d.bitPattern):\(offset)"
        case .parameter(let name): return "param:\(name)"
        }
    }
}
