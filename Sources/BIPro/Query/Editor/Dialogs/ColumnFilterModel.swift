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
        let dateOnly = sourceType == .date
        var seen = Set<String>()
        var rebuilt: [ColumnFilterOption] = []
        var newSelected = Set<Int>()

        for value in loaded.values {
            guard let literal = MLiteral(value, dateOnly: dateOnly) else { continue }
            let key = Self.literalKey(literal)
            guard seen.insert(key).inserted else { continue }
            let idx = rebuilt.count
            let label = Self.displayLabel(for: value, sourceType: sourceType)
            rebuilt.append(ColumnFilterOption(id: idx, label: label, literal: literal, count: existingCounts[key]))
            if !uncheckedLiterals.contains(key) {
                newSelected.insert(idx)
            }
        }

        options = rebuilt
        selectedIDs = newSelected
        if !loaded.isComplete || rebuilt.count >= distinctLimit {
            completeness = .distinctLimitReached(limit: distinctLimit)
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
        let dateOnly = sourceType == .date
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
            guard let literal = MLiteral(value, dateOnly: dateOnly), let count = counts[value] else { continue }
            let label = displayLabel(for: value, sourceType: sourceType)
            out.append(ColumnFilterOption(id: out.count, label: label, literal: literal, count: count))
        }
        return (out, hasErrors)
    }

    /// Kiểm tra xem bước đang chọn có phải bước sắp xếp hay lọc của riêng cột này không (khớp quan sát W0).
    static func detectStepState(stepExpression: String?, columnName: String) -> (hasSort: Bool, hasFilter: Bool) {
        guard let expr = stepExpression?.trimmingCharacters(in: .whitespacesAndNewlines), !expr.isEmpty else {
            return (false, false)
        }
        let escapedCol = columnName.replacingOccurrences(of: "\"", with: "\"\"")
        let isSort = expr.hasPrefix("Table.Sort(") && expr.contains("\"\(escapedCol)\"")
        let isFilter = expr.hasPrefix("Table.SelectRows(") && expr.contains("[\(columnName)]")
        return (isSort, isFilter)
    }

    static func filterSubmenuTitle(for daxType: DAXType) -> Bilingual {
        switch daxType {
        case .string: Bilingual(vi: "Bộ lọc văn bản", en: "Text Filters")
        case .integer, .double, .currency: Bilingual(vi: "Bộ lọc số", en: "Number Filters")
        case .dateTime: Bilingual(vi: "Bộ lọc ngày", en: "Date Filters")
        case .boolean: Bilingual(vi: "Bộ lọc Đúng-Sai", en: "Boolean Filters")
        }
    }

    static func filterSubmenuEntries(for daxType: DAXType) -> [ColumnFilterOperatorMenuEntry] {
        func b(_ vi: String, _ en: String) -> Bilingual { Bilingual(vi: vi, en: en) }
        switch daxType {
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
