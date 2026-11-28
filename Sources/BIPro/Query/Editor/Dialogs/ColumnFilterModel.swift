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

struct ColumnFilterOperatorMenuEntry: Identifiable, Equatable, Sendable {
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
        loadMoreHandler: (@Sendable (String, Int) async -> DistinctValues?)? = nil
    ) {
        self.columnName = columnName
        self.daxType = daxType
        self.sourceType = sourceType
        self.options = previewOptions
        self.selectedIDs = Set(previewOptions.map(\.id))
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
        if selectAllState == .all {
            for id in visibleIDs { selectedIDs.remove(id) }
        } else {
            for id in visibleIDs { selectedIDs.insert(id) }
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

        let sorted = Self.sortOptions(rawOptions)
        var newSelected = Set<Int>()
        for option in sorted {
            if !uncheckedLiterals.contains(Self.literalKey(option.literal)) {
                newSelected.insert(option.id)
            }
        }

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
    /// - Chọn hết hoặc bỏ hết: trả `nil` (vô hiệu nút OK).
    func buildCommand() -> StepCommand? {
        if isSearching {
            let chosen = visibleOptions.filter { selectedIDs.contains($0.id) }.map(\.literal)
            guard !chosen.isEmpty else { return nil }
            return .filterEquals(column: columnName, values: chosen)
        }

        let selected = options.filter { selectedIDs.contains($0.id) }.map(\.literal)
        let excluded = options.filter { !selectedIDs.contains($0.id) }.map(\.literal)
        guard !selected.isEmpty, !excluded.isEmpty else { return nil }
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
            let cmp = a.localizedCaseInsensitiveCompare(b)
            if cmp != .orderedSame { return cmp == .orderedAscending }
            return a < b
        default:
            let lt = literalTypeRank(lhs.literal)
            let rt = literalTypeRank(rhs.literal)
            if lt != rt { return lt < rt }
            return lhs.label < rhs.label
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
        case .dateTimeZone: return Bilingual(vi: "Bộ lọc ngày", en: "Date Filters")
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
        func b(_ vi: String, _ en: String) -> Bilingual { Bilingual(vi: vi, en: en) }
        let effectiveType: DAXType = switch sourceType {
        case .time, .dateTimeZone: .dateTime
        case .duration: .double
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
                ColumnFilterOperatorMenuEntry(id: "notEquals", title: b("Không bằng…", "Does Not Equal…"), initialOperator: .notEquals),
                ColumnFilterOperatorMenuEntry(id: "before", title: b("Trước…", "Before…"), initialOperator: .lessThan, separatorBefore: true),
                ColumnFilterOperatorMenuEntry(id: "beforeOrEqual", title: b("Trước hoặc bằng…", "Before Or Equal To…"), initialOperator: .lessThanOrEqual),
                ColumnFilterOperatorMenuEntry(id: "after", title: b("Sau…", "After…"), initialOperator: .greaterThan),
                ColumnFilterOperatorMenuEntry(id: "afterOrEqual", title: b("Sau hoặc bằng…", "After Or Equal To…"), initialOperator: .greaterThanOrEqual),
                ColumnFilterOperatorMenuEntry(id: "between", title: b("Trong khoảng…", "Between…"), initialOperator: .greaterThanOrEqual, secondOperator: .lessThanOrEqual, separatorBefore: true),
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
        }
    }
}
