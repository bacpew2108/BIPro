// Phase F (T006, T057): trạng thái của Query Editor, để giao diện (gói F-UI) vẽ từ đây.
//
// Mỗi truy vấn là danh sách bước M (`MEngine.MQuery`). Bảng nền là kết quả đã nạp của bước cuối phần nguồn.
// Khi sửa cấu trúc phần nguồn, editor tính lại từ M; snapshot Undo giữ vị trí của bảng nền.

import ColumnStore
import Foundation
import MEngine
import Observation
import PBIXKit

public struct QueryStep: Identifiable, Sendable, Equatable {
    public let id: UUID
    /// Tên bước, duy nhất trong truy vấn ("Source", "Promoted Headers", ...).
    public var name: String
    /// Biểu thức M của bước.
    public var expression: String
    /// `nil` cho bước tuỳ ý (Advanced Editor); xem `StepKind`.
    public var kind: String?

    public init(id: UUID = UUID(), name: String, expression: String, kind: String? = nil) {
        self.id = id
        self.name = name
        self.expression = expression
        self.kind = kind
    }
}

public struct QueryModel: Identifiable, Sendable, Equatable {
    public let id: UUID
    public var name: String
    public var steps: [QueryStep]
    /// Cờ "Enable load".
    public var enableLoad: Bool
    /// Số bước đầu kết thúc tại bảng nền. Khả năng chỉnh sửa do `stepEditability(at:)` quyết định.
    public var lockedStepCount: Int
    /// M trước lần đổi tên bước đầu tiên kể từ lần chỉnh sửa ảnh hưởng giá trị gần nhất.
    fileprivate var sourceBeforeStepRename: String?
    /// Bảng mô hình đã nạp từ truy vấn này; `nil` khi chưa Close & Apply.
    public var loadedTableName: String?
    /// Văn bản M ở lần Close & Apply gần nhất (để biết truy vấn đã sửa chưa).
    public var appliedSource: String?
    /// Dữ liệu nguồn đã đổi so với lúc nạp (sau "Làm mới nguồn" đọc ra dữ liệu khác): Close & Apply thay bảng dù M không đổi.
    public var dataChanged = false
    /// Tên mà truy vấn đang được lưu trong file dưới dạng truy vấn không nạp (dòng `Expression`, Enable load tắt); `nil` khi không có dòng nào.
    public var savedQueryName: String?

    public init(id: UUID = UUID(), name: String, steps: [QueryStep] = [], enableLoad: Bool = true, lockedStepCount: Int = 0,
                loadedTableName: String? = nil, appliedSource: String? = nil) {
        self.id = id
        self.name = name
        self.steps = steps
        self.enableLoad = enableLoad
        self.lockedStepCount = lockedStepCount
        self.loadedTableName = loadedTableName
        self.appliedSource = appliedSource
    }

    /// Truy vấn dạng `MQuery` (kết quả là bước cuối).
    public var mquery: MQuery {
        MQuery(steps: steps.map { MStep(name: $0.name, expression: $0.expression) }, resultName: steps.last?.name ?? "")
    }

    /// Văn bản M đầy đủ (Advanced Editor, `Partition.QueryDefinition`).
    public var source: String { mquery.source }

    /// Chưa nạp, hoặc đã sửa sau lần Close & Apply gần nhất.
    public var isModified: Bool { appliedSource != source || dataChanged }

    fileprivate var valuesMayHaveChanged: Bool { appliedSource != (sourceBeforeStepRename ?? source) || dataChanged }
}

/// Một cột của biểu đồ phân bố trong column profile.
public struct ProfileBucket: Sendable, Equatable {
    public let label: String
    public let count: Int

    public init(label: String, count: Int) {
        self.label = label
        self.count = count
    }
}

/// Số liệu một cột trên 1000 dòng đầu (column profile).
public struct ColumnProfile: Sendable, Equatable {
    public let columnName: String
    public let valid: Int
    public let error: Int
    public let empty: Int
    public let distinct: Int
    public let unique: Int
    /// Giá trị nhỏ nhất, lớn nhất, trung bình đã định dạng (cột số, ngày); `nil` khi không có.
    public let min: String?
    public let max: String?
    public let average: String?
    public let distribution: [ProfileBucket]

    public init(columnName: String, valid: Int, error: Int, empty: Int, distinct: Int, unique: Int,
                min: String? = nil, max: String? = nil, average: String? = nil, distribution: [ProfileBucket] = []) {
        self.columnName = columnName
        self.valid = valid
        self.error = error
        self.empty = empty
        self.distinct = distinct
        self.unique = unique
        self.min = min
        self.max = max
        self.average = average
        self.distribution = distribution
    }
}

/// Kết quả của một lệnh Ribbon (`QueryEditorState.perform`).
public enum StepCommandOutcome: Equatable, Sendable {
    case applied
    /// Bước đang chọn không phải bước cuối: Desktop hỏi "Insert Step" trước khi chèn. Gọi lại với `confirmInsert: true` nếu đồng ý.
    case needsInsertConfirmation
    /// Drill Down từ bước giữa: Desktop hỏi trước khi thay các bước sau.
    case needsNavigationConfirmation
    case rejected(String)
}

@MainActor
@Observable
public final class QueryEditorState {
    public var queries: [QueryModel] = []
    public var selectedQueryID: UUID?
    /// Chỉ số bước đang chọn trong truy vấn đang chọn; `nil` khi chưa có bước.
    public private(set) var selectedStepIndex: Int?
    /// Bảng xem trước tại bước đang chọn (tối đa 1000 dòng).
    public var preview: TableData?
    public var profiles: [ColumnProfile] = []
    /// Lúc tính xong bản xem trước đang hiện (thanh trạng thái "PREVIEW DOWNLOADED AT", Phase J).
    public private(set) var previewDate: Date?
    /// Bước vừa đổi mà bản xem trước chưa tính xong.
    public private(set) var isPreviewPending = false
    /// Lỗi của bước đang chọn (hiện ở lưới); `nil` khi bước tính được.
    public var errorMessage: String?
    /// Tên bước → thông điệp lỗi của lần xem trước gần nhất (dấu cảnh báo cạnh bước).
    public private(set) var stepErrors: [String: String] = [:]
    /// Có thay đổi chưa "Close & Apply".
    public var hasPendingChanges = false
    /// Lý do Close & Apply bị từ chối (hiện ở thanh dưới); `nil` khi chưa áp dụng hoặc đã xong. Lead gán sau khi gọi `closeAndApply`.
    public var applyMessage: String?
    /// Đang áp dụng (nút Close & Apply tắt, hiện vòng quay).
    public var isApplying = false

    @ObservationIgnored private var bases: [UUID: TableData] = [:]
    /// Bảng nền nạp lười (bảng lớn trong file): chỉ dựng khi truy vấn được xem trước hoặc áp dụng, ngoài luồng chính.
    @ObservationIgnored private var baseLoaders: [UUID: @Sendable () -> TableData?] = [:]
    /// Lần dựng đang chạy: xem trước và Close & Apply cùng chờ một lần, không dựng hai lần và không chạy khi chưa có nền.
    @ObservationIgnored private var baseTasks: [UUID: Task<TableData?, Never>] = [:]
    @ObservationIgnored private var caches: [UUID: MPreviewCache] = [:]
    @ObservationIgnored private var cacheSignatures: [UUID: String] = [:]
    @ObservationIgnored private var sourcePreviewCaches: [UUID: (signature: String, cache: MPreviewCache)] = [:]
    @ObservationIgnored private var dependencyResults: [UUID: (signature: String, table: TableData)] = [:]
    @ObservationIgnored private var parameters: [String: (source: String, expression: MExpression)] = [:]
    @ObservationIgnored private var undoStack: [Snapshot] = []
    @ObservationIgnored private var redoStack: [Snapshot] = []
    @ObservationIgnored private var generation = 0
    /// Lưới có thể trình bày list/record/scalar dưới dạng bảng, nhưng lệnh bảng cần giá trị M gốc.
    @ObservationIgnored private var nonTablePreview: (query: QueryModel, step: Int, kind: String)?
    @ObservationIgnored private var refreshTask: Task<Void, Never>?
    @ObservationIgnored private var distinctRequests: [UUID: Task<DistinctValues?, Never>] = [:]

    private struct Snapshot {
        let queries: [QueryModel]
        let selectedQueryID: UUID?
        let selectedStepIndex: Int?
        let pending: Bool
    }

    public init() {}

    public var selectedQuery: QueryModel? { queries.first { $0.id == selectedQueryID } }
    public var canUndo: Bool { !undoStack.isEmpty }
    public var canRedo: Bool { !redoStack.isEmpty }

    // MARK: Chọn

    /// Chọn truy vấn; bước đang chọn chuyển sang bước cuối của truy vấn đó (như Desktop).
    public func selectQuery(_ id: UUID) {
        guard let query = queries.first(where: { $0.id == id }) else { return }
        selectedQueryID = id
        selectedStepIndex = query.steps.isEmpty ? nil : query.steps.count - 1
        scheduleRefresh()
    }

    /// Chọn bước; chỉ số ngoài phạm vi bị bỏ qua.
    public func selectStep(_ index: Int) {
        guard let query = selectedQuery, query.steps.indices.contains(index) else { return }
        selectedStepIndex = index
        scheduleRefresh()
    }

    // MARK: Nạp truy vấn

    /// Thêm truy vấn (từ Get Data hoặc đọc từ file). `base` là bảng kết quả của các bước khoá; `nil` thì xem trước các bước khoá báo thiếu dữ liệu.
    /// Không vào ngăn xếp hoàn tác và không đánh dấu thay đổi chưa áp dụng (truy vấn chưa nạp vẫn `isModified`).
    public func addQuery(_ query: QueryModel, base: TableData?) {
        queries.append(query)
        if let base { bases[query.id] = base }
        if selectedQueryID == nil { selectQuery(query.id) }
    }

    /// Như `addQuery(_:base:)` nhưng bảng nền dựng lười bằng `baseLoader` (chạy ngoài luồng chính, một lần, khi cần).
    public func addQuery(_ query: QueryModel, baseLoader: @escaping @Sendable () -> TableData?) {
        queries.append(query)
        baseLoaders[query.id] = baseLoader
        if selectedQueryID == nil { selectQuery(query.id) }
    }

    /// Dựng bảng nền lười của truy vấn nếu chưa dựng (không thử lại khi `baseLoader` trả `nil`).
    private func ensureBase(_ query: QueryModel) async {
        guard bases[query.id] == nil else { return }
        if baseTasks[query.id] == nil, let loader = baseLoaders.removeValue(forKey: query.id) {
            baseTasks[query.id] = Task.detached(priority: .userInitiated) { loader() }
        }
        guard let task = baseTasks[query.id] else { return }
        let base = await task.value
        if let base, bases[query.id] == nil { bases[query.id] = base }
        baseTasks[query.id] = nil
    }

    /// Truy vấn từ bảng vừa nạp bằng Get Data. Kết quả phần nguồn là bảng đã nạp.
    public func addQuery(from loaded: LoadedTable) {
        let steps = loaded.initialSteps
        let name = TableNaming.uniqueName(loaded.queryName, taken: Set(queries.map(\.name)).union(parameterNames))
        let query = QueryModel(name: name, steps: steps.isEmpty ? [QueryStep(name: "Source", expression: "#table({}, {})", kind: StepKind.source)] : steps,
                               lockedStepCount: max(steps.count, 1), loadedTableName: loaded.status == .new ? nil : loaded.name)
        addQuery(query, base: loaded.data)
    }

    /// Tách văn bản M thành truy vấn. Không phân tích được thì giữ nguyên văn làm một bước tuỳ ý (data-model.md).
    static func model(name: String, source: String, tableName: String?, locked: Bool) -> QueryModel {
        let steps: [QueryStep]
        if var parsed = try? MQuery.parse(source) {
            if parsed.resultName != parsed.steps.last?.name {
                let name = StepFactory.uniqueName("Result", existing: Set(parsed.steps.map(\.name)))
                parsed.steps.append(MStep(name: name, expression: MQuery.reference(to: parsed.resultName)))
            }
            steps = parsed.steps.map { QueryStep(name: $0.name, expression: $0.expression, kind: StepKind.file) }
        } else {
            steps = [QueryStep(name: "Source", expression: source, kind: StepKind.custom)]
        }
        var query = QueryModel(name: name, steps: steps, lockedStepCount: locked ? steps.count : 0, loadedTableName: tableName)
        query.appliedSource = query.source
        return query
    }

    // MARK: Lệnh Ribbon

    /// Thêm bước cho lệnh Ribbon ngay sau bước đang chọn. Bước đang chọn không phải bước cuối thì cần `confirmInsert` (hộp "Insert Step").
    @discardableResult
    public func perform(_ command: StepCommand, confirmInsert: Bool = false, confirmNavigation: Bool = false) -> StepCommandOutcome {
        guard let queryIndex = selectedQueryIndex, let index = selectedStepIndex else { return .rejected(biN("Chưa có truy vấn nào được chọn.", "No query is selected.")) }
        var query = queries[queryIndex]
        guard query.steps.indices.contains(index) else { return .rejected(biN("Không có bước này.", "There is no such step.")) }
        if let reason = tableCommandError(in: query, at: index) { return .rejected(reason) }
        if case .drillDown(let column, let row) = command {
            return drillDown(column: column, row: row, at: index, queryIndex: queryIndex, confirmed: confirmNavigation)
        }
        let changesSavedPrefix = index + 1 < query.lockedStepCount
        if changesSavedPrefix, let reason = lockedReason(query, index) { return .rejected(reason) }
        let new = StepFactory.steps(for: command, after: query.steps[index].name, existingNames: Set(query.steps.map(\.name)),
                                      currentQuery: query.name)
        guard !new.isEmpty else { return .rejected(biN("Lệnh này chưa cài.", "This command is not implemented yet.")) }
        if index < query.steps.count - 1, !confirmInsert { return .needsInsertConfirmation }
        if changesSavedPrefix { query.lockedStepCount = 0 }
        var mquery = query.mquery
        mquery.insert(new, afterStepAt: index)
        let kinds = Dictionary(new.map { ($0.name, StepKind.custom) }, uniquingKeysWith: { a, _ in a })
        query = reshaped(query, from: mquery, newKinds: kinds)
        commit(query, at: queryIndex, select: index + new.count)
        return .applied
    }

    private func drillDown(column: String, row: Int?, at index: Int, queryIndex: Int, confirmed: Bool) -> StepCommandOutcome {
        var query = queries[queryIndex]
        let prefix = Array(query.steps.prefix(index + 1))
        guard let step = Self.drillDownStep(column: column, row: row, after: prefix, queryName: query.name) else {
            return .rejected(Self.invalidDrillDown)
        }
        if prefix.count < query.lockedStepCount {
            if let reason = lockedReason(query, index) { return .rejected(reason) }
            query.lockedStepCount = 0
        }
        if prefix.count < query.steps.count, !confirmed { return .needsNavigationConfirmation }
        query.steps = prefix + [step]
        if query.loadedTableName == nil { query.enableLoad = false }
        commit(query, at: queryIndex, select: prefix.count)
        return .applied
    }

    func createDrillDownQuery(column: String, row: Int?) -> String? {
        guard let original = selectedQuery, let index = selectedStepIndex, original.steps.indices.contains(index) else {
            return biN("Chưa có bước nào được chọn.", "No step is selected.")
        }
        if let reason = tableCommandError(in: original, at: index) { return reason }
        let name = TableNaming.uniqueName(column, taken: Set(queries.map(\.name)).union(parameterNames))
        let prefix = original.steps.prefix(index + 1).map { QueryStep(name: $0.name, expression: $0.expression, kind: $0.kind) }
        guard let drill = Self.drillDownStep(column: column, row: row, after: prefix, queryName: name) else {
            return Self.invalidDrillDown
        }
        let canReuse = original.lockedStepCount <= prefix.count && !queriesWithChangedDependencies().contains(original.name)
        let copy = QueryModel(name: name, steps: prefix + [drill], enableLoad: false,
                              lockedStepCount: canReuse ? original.lockedStepCount : 0)
        undoStack.append(snapshot())
        redoStack.removeAll()
        if copy.lockedStepCount > 0 {
            bases[copy.id] = bases[original.id]
            baseLoaders[copy.id] = baseLoaders[original.id]
            baseTasks[copy.id] = baseTasks[original.id]
        }
        queries.append(copy)
        hasPendingChanges = true
        selectQuery(copy.id)
        return nil
    }

    private func tableCommandError(in query: QueryModel, at index: Int) -> String? {
        guard let value = nonTablePreview, value.query == query, value.step == index else { return nil }
        return biN("Lệnh cần một bảng, nhưng bước đang chọn trả về \(value.kind).",
                   "The command requires a table, but the selected step returns \(value.kind).")
    }

    private static func drillDownStep(column: String, row: Int?, after prefix: [QueryStep], queryName: String) -> QueryStep? {
        guard let previous = prefix.last, let step = StepFactory.steps(
            for: .drillDown(column: column, row: row), after: previous.name,
            existingNames: Set(prefix.map(\.name)), currentQuery: queryName
        ).first else { return nil }
        return QueryStep(name: step.name, expression: step.expression, kind: row == nil ? StepKind.custom : StepKind.navigation)
    }

    private static var invalidDrillDown: String {
        biN("Cột hoặc chỉ số dòng không hợp lệ cho Drill Down.", "Invalid column or row index for Drill Down.")
    }

    // MARK: Lọc theo danh sách giá trị

    /// Bước đang chọn đứng trước bước khác, nên thêm bước ở đây là chèn giữa.
    var isIntermediateStepSelected: Bool {
        guard let query = selectedQuery, let index = selectedStepIndex else { return false }
        return index < query.steps.count - 1
    }

    /// Hộp lọc ở mũi tên cột. Bước đang chọn lọc theo danh sách giá trị (hay `each true`) thì danh sách lấy từ bước liền trước, chỉ
    /// tính dòng qua điều kiện của cột khác, và OK sửa chính bước đó (V-1); không thì danh sách lấy từ bản xem trước và OK thêm bước.
    /// Bước đã lưu trong tệp chỉ sửa tại chỗ khi `readingSource`: phải đọc lại nguồn và Apply sẽ thay bảng đã lưu.
    func columnFilter(for column: String, readingSource: Bool = false) async -> ColumnFilterModel? {
        guard let query = selectedQuery, let step = selectedStepIndex, query.steps.indices.contains(step), let table = preview,
              let index = table.index(ofColumn: column), table.structured[index] == nil, table.nested[index] == nil else { return nil }
        let rewriting = await rewritableFilter(column: column, query: query, step: step, readingSource: readingSource)
        guard selectedQuery == query, selectedStepIndex == step else { return nil }
        let source = rewriting?.input ?? table
        guard let sourceIndex = source.index(ofColumn: column) else { return nil }
        let (options, hasErrors) = rewriting.map { ($0.options, $0.hasErrors) } ?? ColumnFilterModel.previewOptions(from: source, columnIndex: sourceIndex)
        let flags = ColumnFilterModel.detectStepState(stepExpression: query.steps[step].expression, columnName: column)
        let listQuery = rewriting?.listQuery
        return ColumnFilterModel(
            columnName: column,
            daxType: source.columns[sourceIndex].data.type,
            sourceType: source.columns[sourceIndex].sourceType,
            previewOptions: options,
            previewRowCount: source.rowCount,
            hasColumnErrors: hasErrors,
            hasActiveSort: flags.hasSort,
            hasActiveFilter: flags.hasFilter,
            canClearCurrentStep: !StepEditabilityDisplay.isLocked(stepEditability(at: step)),
            selectedIDs: rewriting?.selected,
            selectsUnseenValues: rewriting?.filter.excludes(column) ?? true,
            rewrittenStep: rewriting.map {
                ColumnFilterModel.RewrittenStep(queryID: query.id, index: step, expression: query.steps[step].expression, filter: $0.filter)
            },
            loadMoreHandler: { [weak self] name, limit in await self?.loadDistinctValues(column: name, limit: limit, from: listQuery) }
        )
    }

    private struct RewritableFilter {
        let filter: ValueListFilter
        /// Truy vấn mà bước đang chọn chỉ còn điều kiện của cột khác: nguồn của danh sách giá trị.
        let listQuery: QueryModel
        let input: TableData
        let options: [ColumnFilterOption]
        let hasErrors: Bool
        let selected: Set<Int>
    }

    /// Bước đang chọn đã lưu trong tệp và có điều kiện của cột này: sửa tại chỗ (như Desktop) cần đọc lại nguồn.
    func savedFilterNeedsSource(for column: String) -> Bool {
        guard let query = selectedQuery, let step = selectedStepIndex, query.steps.indices.contains(step), step > 0,
              step < query.lockedStepCount, lockedReason(query, step) == nil,
              let filter = ValueListFilter(expression: query.steps[step].expression) else { return false }
        return filter.input == query.steps[step - 1].name && filter.columns.contains(column)
    }

    private func rewritableFilter(column: String, query: QueryModel, step: Int, readingSource: Bool) async -> RewritableFilter? {
        guard step > 0, step >= query.lockedStepCount || (readingSource && lockedReason(query, step) == nil),
              let filter = ValueListFilter(expression: query.steps[step].expression),
              filter.input == query.steps[step - 1].name else { return nil }
        var listQuery = query
        if step < query.lockedStepCount { listQuery.lockedStepCount = 0 }
        listQuery.steps = Array(query.steps.prefix(step + 1))
        listQuery.steps[step].expression = filter.expression(without: column)
        guard case .table(let input)? = try? await previewValue(for: listQuery, step: step, rowLimit: ColumnProfiler.defaultRowLimit),
              let index = input.index(ofColumn: column), input.structured[index] == nil, input.nested[index] == nil else { return nil }
        var (options, hasErrors) = ColumnFilterModel.previewOptions(from: input, columnIndex: index)
        if let missing = await filter.values(missingFrom: options.map(\.literal), like: input.columns[index]) {
            let named = ColumnFilterModel.previewOptions(from: missing, columnIndex: 0).options
            options = ColumnFilterModel.adding(named.map { ColumnFilterOption(id: $0.id, label: $0.label, literal: $0.literal, count: nil) },
                                               to: options)
        }
        guard let kept = await filter.keeps(options.map(\.literal), column: column) else { return nil }
        return RewritableFilter(filter: filter, listQuery: listQuery, input: input, options: options, hasErrors: hasErrors,
                                selected: Set(zip(options, kept).filter(\.1).map(\.0.id)))
    }

    /// Chèn bước ở đây nằm giữa các bước đã lưu trong tệp: phải đọc lại nguồn và Apply sẽ thay bảng đã lưu.
    var insertingRereadsSource: Bool {
        guard let query = selectedQuery, let index = selectedStepIndex else { return false }
        return index + 1 < query.lockedStepCount
    }

    /// OK của hộp lọc. Chọn giá trị từ danh sách không hỏi "Insert Step" (V-2), trừ khi việc chèn buộc đọc lại nguồn.
    func applyColumnFilter(_ command: StepCommand, from model: ColumnFilterModel) -> StepCommandOutcome {
        guard let target = rewriteTarget(of: model) else { return perform(command, confirmInsert: !insertingRereadsSource) }
        // Bấm OK mà không đổi gì thì không viết lại bước.
        if model.isUnchanged { return .applied }
        var condition = StepFactory.valueCondition(for: command)
        // Tích lại hết: bỏ nhóm điều kiện của cột (Desktop; không còn nhóm nào thì `each true`).
        if case .excludeValues(_, let values) = command, values.isEmpty { condition = nil }
        else if condition == nil { return .rejected(biN("Lệnh này chưa cài.", "This command is not implemented yet.")) }
        return rewriteStep(at: target.index, to: target.filter.expression(replacing: model.columnName, with: condition))
    }

    /// Clear Filter của hộp lọc. Bước gộp nhiều cột thì chỉ bỏ nhóm của cột này [SUY ĐOÁN]; không thì xoá bước đang chọn.
    func clearColumnFilter(_ model: ColumnFilterModel) -> String? {
        if let target = rewriteTarget(of: model), target.filter.columns.count > 1, target.filter.columns.contains(model.columnName) {
            if case .rejected(let reason) = rewriteStep(at: target.index, to: target.filter.expression(without: model.columnName)) { return reason }
            return nil
        }
        guard let index = selectedStepIndex else { return biN("Chưa có bước nào được chọn.", "No step is selected.") }
        return deleteStep(at: index)
    }

    /// Bước mà hộp lọc đã đọc, khi nó vẫn là bước đang chọn và chưa đổi.
    private func rewriteTarget(of model: ColumnFilterModel) -> ColumnFilterModel.RewrittenStep? {
        guard let target = model.rewrittenStep, let query = selectedQuery, query.id == target.queryID, selectedStepIndex == target.index,
              query.steps.indices.contains(target.index), query.steps[target.index].expression == target.expression else { return nil }
        return target
    }

    private func rewriteStep(at index: Int, to expression: String) -> StepCommandOutcome {
        guard let queryIndex = selectedQueryIndex else { return .rejected(biN("Chưa có truy vấn nào được chọn.", "No query is selected.")) }
        var query = queries[queryIndex]
        if index < query.lockedStepCount { query.lockedStepCount = 0 }
        query.steps[index].expression = expression
        query.steps[index].kind = StepKind.custom
        commit(query, at: queryIndex, select: index)
        return .applied
    }

    // MARK: Sửa bước

    /// Xoá bước. Từ chối với bước khoá. Bước đứng sau trỏ vào bước bị xoá được nối về bước đứng trước ([SUY ĐOÁN], xem `MQuery.removeStep`).
    @discardableResult
    public func deleteStep(at index: Int) -> String? {
        guard let queryIndex = selectedQueryIndex, queries[queryIndex].steps.indices.contains(index) else { return biN("Không có bước này.", "There is no such step.") }
        var query = queries[queryIndex]
        if let reason = lockedReason(query, index) { return reason }
        if query.steps.count == 1 { return biN("Truy vấn phải có ít nhất một bước.", "A query must have at least one step.") }
        if index < query.lockedStepCount { query.lockedStepCount = 0 }
        var mquery = query.mquery
        mquery.removeStep(at: index)
        commit(reshaped(query, from: mquery), at: queryIndex, select: min(index, mquery.steps.count - 1))
        return nil
    }

    /// Đổi tên bước (và các tham chiếu ở bước sau). Tên rỗng hoặc trùng bị từ chối.
    @discardableResult
    public func renameStep(at index: Int, to newName: String) -> String? {
        guard let queryIndex = selectedQueryIndex, queries[queryIndex].steps.indices.contains(index) else { return biN("Không có bước này.", "There is no such step.") }
        var query = queries[queryIndex]
        if let reason = lockedReason(query, index) { return reason }
        let name = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        if name.isEmpty { return biN("Tên bước không được để trống.", "The step name can't be empty.") }
        if query.steps.enumerated().contains(where: { $0.offset != index && $0.element.name == name }) { return biN("Đã có bước tên \"\(name)\".", "A step named \"\(name)\" already exists.") }
        guard name != query.steps[index].name else { return nil }
        query.sourceBeforeStepRename = query.sourceBeforeStepRename ?? query.source
        var mquery = query.mquery
        mquery.renameStep(at: index, to: name)
        var renamed = reshaped(query, from: mquery, keepingIDsByIndex: true)
        // Bước điều hướng đã đổi tên hiện tên người dùng đặt, không còn nhãn "Navigation".
        if renamed.steps[index].kind == StepKind.navigation { renamed.steps[index].kind = StepKind.custom }
        commit(renamed, at: queryIndex, select: index, preservesValues: true)
        return nil
    }

    /// Sửa biểu thức M của bước (thanh công thức). Công thức sai cú pháp vẫn ghi vào bước như Desktop (V-3): bản xem trước báo lỗi
    /// và Close & Apply bị chặn (`closeAndApply`).
    @discardableResult
    public func setExpression(at index: Int, _ expression: String) -> String? {
        guard let queryIndex = selectedQueryIndex, queries[queryIndex].steps.indices.contains(index) else { return biN("Không có bước này.", "There is no such step.") }
        var query = queries[queryIndex]
        if let reason = lockedReason(query, index) { return reason }
        let text = expression.trimmingCharacters(in: .whitespacesAndNewlines)
        // Thanh công thức gửi lại khi mất tiêu điểm: không đổi chữ thì không phải thay đổi (không bật "Đã sửa").
        if text == query.steps[index].expression { return nil }
        if text.isEmpty { return biN("Công thức không được để trống.", "The formula can't be empty.") }
        if index < query.lockedStepCount { query.lockedStepCount = 0 }
        query.steps[index].expression = text
        query.steps[index].kind = StepKind.custom
        commit(query, at: queryIndex, select: index)
        return nil
    }

    /// Lưới Enter Data của bước `index` nếu đó là bước Source của truy vấn Enter Data (bánh răng mở hộp "Tạo bảng" ở chế độ sửa).
    func enterDataSource(at index: Int) -> EnterDataTable? {
        guard let query = selectedQuery, query.steps.indices.contains(index), query.steps[index].name == "Source" else { return nil }
        return EnterDataTable(name: query.name, m: query.source)
    }

    /// OK của hộp "Tạo bảng" ở chế độ sửa: thay biểu thức bước Source bằng M mới (các bước sau giữ nguyên, như Desktop).
    @discardableResult
    func setEnterData(_ table: EnterDataTable) -> String? {
        guard let query = selectedQuery, let index = query.steps.firstIndex(where: { $0.name == "Source" }),
              let source = (try? MQuery.parse(table.m))?.steps.first(where: { $0.name == "Source" }) else { return biN("Không có bước Source.", "There is no Source step.") }
        return setExpression(at: index, source.expression)
    }

    /// Đổi chỗ bước với bước kế (`offset` -1 lên, +1 xuống). Không kiểm phụ thuộc: bước hỏng hiện lỗi ở Applied Steps.
    @discardableResult
    public func moveStep(at index: Int, by offset: Int) -> String? {
        guard let queryIndex = selectedQueryIndex else { return biN("Chưa có truy vấn nào được chọn.", "No query is selected.") }
        var query = queries[queryIndex]
        let (target, overflow) = index.addingReportingOverflow(offset)
        guard !overflow, query.steps.indices.contains(index), query.steps.indices.contains(target) else { return biN("Không di chuyển được bước này.", "This step can't be moved.") }
        guard index != target else { return nil }
        if let reason = lockedReason(query, index) ?? lockedReason(query, target) { return reason }
        if min(index, target) < query.lockedStepCount { query.lockedStepCount = 0 }
        query.steps.swapAt(index, target)
        commit(query, at: queryIndex, select: target)
        return nil
    }

    /// Advanced Editor: văn bản M đầy đủ của truy vấn đang chọn.
    public var advancedSource: String { selectedQuery?.source ?? "" }

    /// Áp văn bản M đã sửa ở Advanced Editor. Khi phần nguồn thay đổi, chạy lại từ M thay cho bảng nền đã lưu.
    @discardableResult
    public func applyAdvancedSource(_ text: String) -> String? {
        guard let queryIndex = selectedQueryIndex else { return biN("Chưa có truy vấn nào được chọn.", "No query is selected.") }
        var query = queries[queryIndex]
        let parsed: MQuery
        do { parsed = try MQuery.parse(text) } catch let error as MSyntaxError {
            return biN("Dòng \(error.line), cột \(error.column): \(error.message)", "Line \(error.line), column \(error.column): \(error.message)")
        } catch { return "\(error)" }
        let locked = query.steps.prefix(query.lockedStepCount).map { MStep(name: $0.name, expression: $0.expression) }
        guard parsed.resultName == parsed.steps.last?.name else { return biN("Kết quả sau \"in\" phải là bước cuối cùng.", "The result after \"in\" must be the last step.") }
        if Array(parsed.steps.prefix(locked.count)) != locked { query.lockedStepCount = 0 }
        let byName = Dictionary(query.steps.map { ($0.name, $0) }, uniquingKeysWith: { a, _ in a })
        query.steps = parsed.steps.map { step in
            if var old = byName[step.name] {
                if old.expression != step.expression { old.kind = StepKind.custom }
                old.expression = step.expression
                return old
            }
            return QueryStep(name: step.name, expression: step.expression, kind: StepKind.custom)
        }
        commit(query, at: queryIndex, select: query.steps.count - 1)
        return nil
    }

    // MARK: Truy vấn

    /// Đổi tên truy vấn chưa nạp (tên bảng sẽ là tên truy vấn). Tên rỗng, trùng truy vấn khác hoặc trùng bảng đã có bị từ chối.
    @discardableResult
    public func renameQuery(_ id: UUID, to newName: String, existingTableNames: Set<String> = []) -> String? {
        guard let queryIndex = queries.firstIndex(where: { $0.id == id }) else { return biN("Không có truy vấn này.", "There is no such query.") }
        var query = queries[queryIndex]
        let name = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        if name.isEmpty { return biN("Tên truy vấn không được để trống.", "The query name can't be empty.") }
        if query.loadedTableName != nil { return biN("Truy vấn đã nạp thành bảng \"\(query.loadedTableName!)\": đổi tên bảng ở khung Dữ liệu.", "The query is loaded as table \"\(query.loadedTableName!)\": rename the table in the Data pane.") }
        let others = Set(queries.filter { $0.id != id }.map(\.name)).union(parameterNames).map { $0.lowercased() }
        if others.contains(name.lowercased()) || existingTableNames.contains(where: { $0.lowercased() == name.lowercased() }) {
            return biN("Đã có truy vấn hoặc bảng tên \"\(name)\".", "A query or table named \"\(name)\" already exists.")
        }
        let oldName = query.name
        query.name = name
        // Truy vấn khác đang tham chiếu tên cũ (Merge, Append, tham chiếu) được đổi theo; cùng một bước hoàn tác.
        var renamedOthers: [(Int, QueryModel)] = []
        for (index, other) in queries.enumerated() where index != queryIndex {
            let ownSteps = Set(other.steps.map(\.name))
            guard !ownSteps.contains(oldName) else { continue }
            var updated = other
            for k in updated.steps.indices {
                updated.steps[k].expression = MQuery.renameReference(in: updated.steps[k].expression, from: oldName, to: name)
            }
            if updated.steps.map(\.expression) != other.steps.map(\.expression) { renamedOthers.append((index, updated)) }
        }
        commit(query, at: queryIndex, select: selectedStepIndex)
        for (index, updated) in renamedOthers { queries[index] = updated }
        return nil
    }

    /// Bật hoặc tắt "Enable load". Tắt cho truy vấn đã nạp thì Close & Apply gỡ bảng khỏi mô hình.
    public func setEnableLoad(_ id: UUID, _ value: Bool) {
        guard let queryIndex = queries.firstIndex(where: { $0.id == id }), queries[queryIndex].enableLoad != value else { return }
        var query = queries[queryIndex]
        query.enableLoad = value
        commit(query, at: queryIndex, select: selectedStepIndex)
    }

    // MARK: Hoàn tác

    /// Hoàn tác thay đổi gần nhất của Applied Steps (từng thao tác một).
    public func undo() {
        guard let last = undoStack.popLast() else { return }
        redoStack.append(snapshot())
        restore(last)
    }

    public func redo() {
        guard let next = redoStack.popLast() else { return }
        undoStack.append(snapshot())
        restore(next)
    }

    // MARK: Xem trước

    /// Tính lại xem trước và profile của bước đang chọn. Lần gọi cũ đang chạy bị bỏ kết quả.
    public func refresh() async {
        refreshTask?.cancel()
        await recompute()
    }

    private func recompute() async {
        generation += 1
        let mine = generation
        defer { if mine == generation { isPreviewPending = false } }
        guard let query = selectedQuery, let index = selectedStepIndex, query.steps.indices.contains(index) else {
            preview = nil; profiles = []; errorMessage = nil
            nonTablePreview = nil
            return
        }
        let name = query.steps[index].name
        // Bước đã lưu trong tệp đọc từ bảng đã lưu, kể cả khi bộ đọc M của BI Pro không hiểu nó.
        if index >= query.lockedStepCount, let message = Self.syntaxError(in: query.steps[index].expression) {
            nonTablePreview = nil; preview = nil; profiles = []
            errorMessage = message
            stepErrors[name] = message
            return
        }
        // Mô hình lưu kết quả cuối của phần nguồn. Muốn xem một bước sớm hơn thì chạy chính biểu thức của bước đó.
        let readsSourceStep = index + 1 < query.lockedStepCount
        do {
            let value = try await previewValue(for: query, step: index, rowLimit: ColumnProfiler.defaultRowLimit)
            guard mine == generation, !Task.isCancelled else { return }
            let table: TableData
            if case .table(let value) = value {
                nonTablePreview = nil
                table = value
            } else {
                nonTablePreview = (query, index, value.kindName)
                guard let valueTable = try Self.sourceValuePreview(value, isFinal: index == query.steps.count - 1) else {
                    preview = nil; profiles = []
                    errorMessage = biN("Bước \"\(name)\" không trả về bảng (\(value.kindName)).", "Step \"\(name)\" doesn't return a table (\(value.kindName)).")
                    stepErrors[name] = errorMessage
                    return
                }
                table = valueTable
            }
            preview = table
            previewDate = Date()
            profiles = ColumnProfiler.profile(table).map(Self.profile)
            errorMessage = nil
            stepErrors[name] = nil
        } catch {
            guard mine == generation, !Task.isCancelled else { return }
            nonTablePreview = nil
            preview = (error as? MError)?.incompleteTable?.prefix(ColumnProfiler.defaultRowLimit)
            profiles = preview.map { ColumnProfiler.profile($0).map(Self.profile) } ?? []
            if preview != nil { previewDate = Date() }
            let message: String
            if readsSourceStep, bases[query.id] != nil {
                let reason = Self.message(error, hasBase: false, locked: false)
                message = biN("Không xem trước được bước \"\(name)\": \(reason) Có thể chọn bước cuối phần nguồn để xem bảng đã lưu.", "Couldn't preview step \"\(name)\": \(reason) Select the last source step to see the saved table.")
            } else {
                message = Self.message(error, hasBase: bases[query.id] != nil, locked: index < query.lockedStepCount)
            }
            errorMessage = message
            stepErrors[name] = message
        }
    }

    /// "Làm mới nguồn": chạy M thật của các bước khoá (đọc lại tệp nguồn) thay cho bảng đã lưu trong file. Đọc được thì bảng nền đổi theo
    /// (khác dữ liệu cũ thì truy vấn thành "chưa áp dụng", Close & Apply sẽ thay bảng). Không đọc được (tệp mất, đổi chỗ, nằm trên máy khác)
    /// thì giữ nguyên dữ liệu đã lưu và trả lý do. Truy vấn không có bước khoá sẽ bỏ kết quả xem trước cũ và chạy lại từ nguồn.
    public func refreshSource(of id: UUID) async -> String? {
        guard let index = queries.firstIndex(where: { $0.id == id }) else { return biN("Chưa có truy vấn nào được chọn.", "No query is selected.") }
        let query = queries[index]
        guard query.lockedStepCount > 0, query.lockedStepCount <= query.steps.count else {
            invalidatePreviews()
            scheduleRefresh()
            return nil
        }
        let locked = MQuery(steps: query.steps.prefix(query.lockedStepCount).map { MStep(name: $0.name, expression: $0.expression) },
                            resultName: query.steps[query.lockedStepCount - 1].name)
        let value: MValue
        do {
            let cache = try await preparedCache(for: query, sourcePreview: true, replaying: queriesWithChangedDependencies(), fresh: true)
            value = try await cache.replay(locked)
        } catch {
            return biN("Không làm mới được nguồn của \"\(query.name)\": \(Self.message(error, hasBase: true, locked: true)) Dữ liệu đã lưu trong file được giữ nguyên.", "Couldn't refresh the source of \"\(query.name)\": \(Self.message(error, hasBase: true, locked: true)) The data saved in the file was left unchanged.")
        }
        guard case .table(let fresh) = value else { return biN("Nguồn của \"\(query.name)\" không trả về bảng (\(value.kindName)).", "The source of \"\(query.name)\" doesn't return a table (\(value.kindName)).") }
        await ensureBase(query)
        // Trong lúc chờ đọc nguồn, người dùng có thể đã xoá hoặc đổi thứ tự truy vấn: tìm lại theo id, không dùng chỉ số cũ (lỗi T096).
        guard let current = queries.firstIndex(where: { $0.id == id }), queries[current] == query else { return nil }
        let unchanged = bases[id].map { MTables.identical($0, fresh) } ?? false
        bases[id] = fresh
        invalidatePreviews()
        if !unchanged {
            queries[current].dataChanged = true
            hasPendingChanges = true
        }
        scheduleRefresh()
        return nil
    }

    private func invalidatePreviews() {
        nonTablePreview = nil
        caches.removeAll()
        cacheSignatures.removeAll()
        sourcePreviewCaches.removeAll()
        dependencyResults.removeAll()
    }

    /// Thông báo lỗi cú pháp của một biểu thức bước, `nil` khi đọc được.
    static func syntaxError(in expression: String) -> String? {
        do { _ = try MParser.parse(expression) } catch let error as MSyntaxError {
            return "Expression.SyntaxError: " + biN("Dòng \(error.line), cột \(error.column): \(error.message)", "Line \(error.line), column \(error.column): \(error.message)")
        } catch { return "Expression.SyntaxError: \(error)" }
        return nil
    }

    private static func sourceValuePreview(_ value: MValue, isFinal: Bool) throws -> TableData? {
        switch value {
        case .list(let values):
            return try MTables.build(names: [isFinal ? "List" : "Value"], types: [nil],
                                     columns: [Array(values.prefix(ColumnProfiler.defaultRowLimit))])
        case .record(let fields):
            let shown = fields.prefix(ColumnProfiler.defaultRowLimit)
            return try MTables.build(names: ["Name", "Value"], types: [nil, nil], columns: [shown.map { .text($0.name) }, shown.map(\.value)])
        case .null, .logical, .number, .currency, .date, .dateTime, .dateTimeZone, .time, .duration, .binary, .text:
            return try MTables.build(names: ["Value"], types: [nil], rows: [[value]])
        default:
            return nil
        }
    }

    /// Đánh giá đủ (không cắt dòng) kết quả của truy vấn, cho Close & Apply.
    func evaluateFull(_ query: QueryModel, rowLimit: Int? = nil, replaying: Set<String>? = nil) async throws -> TableData {
        guard !query.steps.isEmpty else { throw MError.expression(biN("Truy vấn không có bước nào.", "The query has no steps.")) }
        let dependents = replaying ?? queriesWithChangedDependencies()
        let effective = dependents.contains(query.name) ? query.mquery : effectiveQuery(query)
        let value = try await preparedCache(for: query, replaying: dependents, fresh: true)
            .replay(effective, rowLimit: rowLimit)
        guard case .table(let table) = value else { throw MError.expression(biN("Kết quả không phải bảng (\(value.kindName)).", "The result isn't a table (\(value.kindName)).")) }
        return table
    }

    private func previewValue(for original: QueryModel, step: Int, rowLimit: Int?) async throws -> MValue {
        // Cắt truy vấn trước bước sai cú pháp phía sau: khi phải chạy cả truy vấn, lỗi đó không lan sang bước đang xem.
        var query = original
        if let broken = query.steps.indices.first(where: {
            $0 > step && $0 >= query.lockedStepCount && Self.syntaxError(in: query.steps[$0].expression) != nil
        }) { query.steps = Array(query.steps.prefix(broken)) }
        let replaying = queriesWithChangedDependencies()
        let readsSourceStep = step + 1 < query.lockedStepCount
        let usesSavedTable = !readsSourceStep && !replaying.contains(query.name) && canUseSavedTable(query)
        let cache = try await preparedCache(for: query, sourcePreview: readsSourceStep, replaying: replaying)
        if usesSavedTable {
            return try await cache.preview(effectiveQuery(query), stepIndex: step, rowLimit: rowLimit)
        }
        return try await cache.preview(query.mquery, stepIndex: step, rowLimit: rowLimit, preserveLazyEvaluation: true)
    }

    /// `from`: truy vấn khác để đọc giá trị ở cùng bước (hộp lọc sửa bước lọc); mặc định là truy vấn đang chọn.
    func loadDistinctValues(column: String, limit: Int, from listQuery: QueryModel? = nil) async -> DistinctValues? {
        guard !Task.isCancelled, limit >= 0, let query = selectedQuery,
              let step = selectedStepIndex, query.steps.indices.contains(step) else { return nil }
        let id = UUID()
        let request = Task { [weak self] () -> DistinctValues? in
            guard let self, !Task.isCancelled,
                  case .table(let table)? = try? await self.previewValue(for: listQuery ?? query, step: step, rowLimit: nil),
                  !Task.isCancelled, let index = table.index(ofColumn: column) else { return nil }
            let scan = Task.detached(priority: .userInitiated) {
                Self.scanDistinctValues(in: table, column: index, limit: limit)
            }
            return await withTaskCancellationHandler { await scan.value } onCancel: { scan.cancel() }
        }
        distinctRequests[id] = request
        defer { distinctRequests[id] = nil }
        let result = await withTaskCancellationHandler { await request.value } onCancel: { request.cancel() }
        guard !Task.isCancelled, !request.isCancelled, selectedQuery == query, selectedStepIndex == step else { return nil }
        return result
    }

    private nonisolated static func scanDistinctValues(in table: TableData, column: Int, limit: Int) -> DistinctValues? {
        var seen: Set<StoredValue> = []
        var values: [StoredValue] = []
        var isComplete = true
        let errors = table.errorMask[column] ?? [:]
        for row in 0..<table.rowCount {
            if row.isMultiple(of: 1024), Task.isCancelled { return nil }
            if errors[row] != nil {
                isComplete = false
                continue
            }
            let value = table.value(row: row, column: column)
            guard !seen.contains(value) else { continue }
            if values.count == limit { return DistinctValues(values: values, isComplete: false) }
            seen.insert(value)
            values.append(value)
        }
        return Task.isCancelled ? nil : DistinctValues(values: values, isComplete: isComplete)
    }

    func message(for error: Error, in query: QueryModel) -> String {
        Self.message(error, hasBase: bases[query.id] != nil, locked: false)
    }

    // MARK: Nội bộ

    private var selectedQueryIndex: Int? { queries.firstIndex { $0.id == selectedQueryID } }
    var parameterNames: Set<String> { Set(parameters.keys) }

    func lockedReason(_ query: QueryModel, _ index: Int) -> String? {
        guard query.steps.indices.contains(index), index < query.lockedStepCount else { return nil }
        let prefix = query.steps.prefix(query.lockedStepCount)
        let knownNames = Set(query.steps.map(\.name)).union(queries.map(\.name)).union(parameters.keys)
        let sources = Set(SourceFunctions.bindings.keys)
        var missing: Set<String> = []
        for step in prefix {
            let expression: MExpression
            do { expression = try MParser.parse(step.expression) } catch {
                let detail = message(for: error, in: query)
                return biN("Không đọc được mã M của bước \"\(step.name)\": \(detail)", "Couldn't parse the M of step \"\(step.name)\": \(detail)")
            }
            let candidates = expression.externalCallNames.union(expression.externalNames.filter { $0.contains(".") })
            missing.formUnion(candidates.subtracting(knownNames).subtracting(sources).filter { !MLibrary.hasBinding($0) })
        }
        guard !missing.isEmpty else { return nil }
        let names = missing.sorted().joined(separator: ", ")
        return biN("Phần nguồn dùng hàm M chưa hỗ trợ: \(names)", "The source steps use unsupported M functions: \(names)")
    }

    /// Truy vấn đã sửa bằng `MQuery` về lại mô hình: giữ id và loại của bước cùng tên.
    private func reshaped(_ query: QueryModel, from mquery: MQuery, newKinds: [String: String] = [:], keepingIDsByIndex: Bool = false) -> QueryModel {
        var result = query
        let byName = Dictionary(query.steps.map { ($0.name, $0) }, uniquingKeysWith: { a, _ in a })
        result.steps = mquery.steps.enumerated().map { offset, step in
            if keepingIDsByIndex, query.steps.indices.contains(offset) {
                var old = query.steps[offset]
                old.name = step.name
                old.expression = step.expression
                return old
            }
            if var old = byName[step.name] {
                old.expression = step.expression
                return old
            }
            return QueryStep(name: step.name, expression: step.expression, kind: newKinds[step.name] ?? StepKind.custom)
        }
        return result
    }

    private func snapshot() -> Snapshot {
        Snapshot(queries: queries, selectedQueryID: selectedQueryID, selectedStepIndex: selectedStepIndex, pending: hasPendingChanges)
    }

    private func restore(_ snapshot: Snapshot) {
        queries = snapshot.queries
        selectedQueryID = snapshot.selectedQueryID
        selectedStepIndex = snapshot.selectedStepIndex
        hasPendingChanges = snapshot.pending
        scheduleRefresh()
    }

    private func commit(_ query: QueryModel, at queryIndex: Int, select step: Int?, preservesValues: Bool = false) {
        undoStack.append(snapshot())
        redoStack.removeAll()
        queries[queryIndex] = query
        if !preservesValues { queries[queryIndex].sourceBeforeStepRename = nil }
        selectedStepIndex = step.map { min(max($0, 0), max(query.steps.count - 1, 0)) }
        hasPendingChanges = true
        scheduleRefresh()
    }

    /// Gọi sau khi Close & Apply thành công: đánh dấu các truy vấn đã áp dụng.
    func markApplied(_ updates: [UUID: (tableName: String?, source: String, savedQueryName: String?)],
                     results: [UUID: TableData]) {
        for index in queries.indices {
            guard let update = updates[queries[index].id] else { continue }
            queries[index].loadedTableName = update.tableName
            queries[index].appliedSource = update.source
            queries[index].savedQueryName = update.savedQueryName
            queries[index].dataChanged = false
            queries[index].sourceBeforeStepRename = nil
            if let table = results[queries[index].id] {
                bases[queries[index].id] = table
                queries[index].lockedStepCount = queries[index].steps.count
            } else {
                queries[index].lockedStepCount = 0
            }
        }
        if !updates.isEmpty { invalidatePreviews() }
        hasPendingChanges = false
        // Sau Apply, mốc hoàn tác ở editor bắt đầu từ dữ liệu vừa áp dụng vào mô hình.
        undoStack.removeAll()
        redoStack.removeAll()
    }

    /// Các truy vấn có dữ liệu đầu vào thay đổi do một truy vấn khác đã sửa.
    func queriesWithChangedDependencies() -> Set<String> {
        var changed = queries.filter(\.valuesMayHaveChanged).map(\.name)
        guard !changed.isEmpty else { return [] }
        let byName = Dictionary(queries.map { ($0.name, $0.mquery) }, uniquingKeysWith: { first, _ in first })
        let graph = dependencyGraph(byName)
        var dependents: [String: [String]] = [:]
        for (name, dependencies) in graph {
            for dependency in dependencies { dependents[dependency, default: []].append(name) }
        }
        var affected: Set<String> = []
        while let name = changed.popLast() {
            for dependent in dependents[name, default: []] where affected.insert(dependent).inserted {
                changed.append(dependent)
            }
        }
        return affected
    }

    /// Chờ bản xem trước của lần đổi gần nhất.
    public func previewSettled() async {
        while isPreviewPending, let task = refreshTask {
            await task.value
            await Task.yield()
        }
    }

    private func scheduleRefresh() {
        isPreviewPending = true
        generation += 1
        for request in distinctRequests.values { request.cancel() }
        refreshTask?.cancel()
        refreshTask = Task { [weak self] in
            guard !Task.isCancelled else { return }
            await self?.recompute()
        }
    }

    /// Chỉ bước cuối phần nguồn có kết quả đã lưu. Nếu bước mới tham chiếu một bước sớm hơn,
    /// phải chạy M để lấy đúng giá trị của bước đó.
    private func canUseSavedTable(_ query: QueryModel) -> Bool {
        let count = query.lockedStepCount
        guard count > 0, count <= query.steps.count else { return false }
        let earlierNames = Set(query.steps.prefix(count - 1).map(\.name))
        return QueryDependencies.references(
            of: MQuery(steps: Array(query.mquery.steps.dropFirst(count)), resultName: query.mquery.resultName),
            among: earlierNames
        ).isEmpty
    }

    private func effectiveQuery(_ query: QueryModel) -> MQuery {
        guard canUseSavedTable(query) else { return query.mquery }
        return MQuery(steps: query.steps.enumerated().map { index, step in
            MStep(name: step.name, expression: index < query.lockedStepCount ? Self.baseBinding : step.expression)
        }, resultName: query.steps.last?.name ?? "")
    }

    private func dependencyGraph(_ queries: [String: MQuery]) -> [String: [String]] {
        let names = Set(queries.keys).union(parameters.keys)
        var graph = queries.mapValues { QueryDependencies.references(of: $0, among: names).sorted() }
        for (name, parameter) in parameters {
            graph[name] = parameter.expression.externalNames.intersection(names).sorted()
        }
        return graph
    }

    /// Bộ nhớ đệm xem trước của truy vấn, môi trường có bảng nền và kết quả của các truy vấn khác mà nó tham chiếu (Merge, Append, tham chiếu).
    /// Truy vấn phụ thuộc đổi thì dựng lại bộ nhớ đệm. Vòng tham chiếu ném lỗi nêu đường vòng.
    private func preparedCache(for query: QueryModel, sourcePreview: Bool = false, replaying: Set<String>,
                               fresh: Bool = false) async throws -> MPreviewCache {
        await ensureBase(query)
        var byName: [String: MQuery] = [:]
        for other in queries where byName[other.name] == nil {
            byName[other.name] = replaying.contains(other.name) ? other.mquery : effectiveQuery(other)
        }
        if sourcePreview { byName[query.name] = query.mquery }
        let graph = dependencyGraph(byName)
        let order = try QueryDependencies.evaluationOrder(for: query.name, in: graph)
        var bindings: [String: MValue] = [:]
        var signature = ""
        for name in order {
            if let parameter = parameters[name] {
                signature += "\(name)\u{3}\(parameter.source)\u{4}"
                let environment = MEnvironment(bindings: bindings.merging(SourceFunctions.bindings) { own, _ in own })
                bindings[name] = try await MEvaluator(environment: environment).evaluate(parameter.expression)
                continue
            }
            guard let dependency = queries.first(where: { $0.name == name }), let effective = byName[name] else { continue }
            await ensureBase(dependency)
            let key = effective.source
            signature += "\(name)\u{3}\(key)\u{4}"
            if !fresh, let cached = dependencyResults[dependency.id], cached.signature == signature {
                bindings[name] = .table(cached.table)
                continue
            }
            var environment = MEnvironment(bindings: bindings.merging(SourceFunctions.bindings) { own, _ in own })
            if let base = bases[dependency.id] { environment.bindings[Self.baseBinding] = .table(base) }
            let value = try await MEvaluator(environment: environment).evaluate(source: effective.source)
            if !fresh, case .table(let table) = value { dependencyResults[dependency.id] = (signature, table) }
            bindings[name] = value
        }
        var environment = MEnvironment(bindings: bindings.merging(SourceFunctions.bindings) { own, _ in own })
        if let base = bases[query.id] { environment.bindings[Self.baseBinding] = .table(base) }
        if fresh { return MPreviewCache(environment: environment) }
        if sourcePreview, let previous = sourcePreviewCaches[query.id], previous.signature == signature { return previous.cache }
        if !sourcePreview, let cache = caches[query.id], cacheSignatures[query.id] == signature { return cache }
        let cache = MPreviewCache(environment: environment)
        if sourcePreview {
            sourcePreviewCaches[query.id] = (signature, cache)
        } else {
            caches[query.id] = cache
            cacheSignatures[query.id] = signature
        }
        return cache
    }

    private static let baseBinding = "__BaseTable"

    private static func message(_ error: Error, hasBase: Bool, locked: Bool) -> String {
        if let m = error as? MError {
            if m.message.contains(baseBinding) { return biN("Chưa có dữ liệu nguồn của truy vấn này.", "This query has no source data yet.") }
            return m.reason == "Expression.Unsupported" ? m.message : "\(m.reason): \(m.message)"
        }
        if let s = error as? MSyntaxError { return biN("Dòng \(s.line), cột \(s.column): \(s.message)", "Line \(s.line), column \(s.column): \(s.message)") }
        return "\(error)"
    }

    private static func profile(_ stats: ColumnStats) -> ColumnProfile {
        func label(_ value: MValue) -> String {
            switch value {
            case .number(let d): NavigatorFormat.cell(.double(d))
            case .currency(let c): NavigatorFormat.cell(.currency(c))
            case .text(let s): NavigatorFormat.cell(.string(s))
            case .logical(let b): NavigatorFormat.cell(.boolean(b))
            case .date(let d), .dateTime(let d): NavigatorFormat.cell(.dateTime(d))
            default: value.kindName
            }
        }
        return ColumnProfile(columnName: stats.name, valid: stats.valid, error: stats.error, empty: stats.empty, distinct: stats.distinct,
                             unique: stats.unique, min: stats.min.map(label), max: stats.max.map(label),
                             average: stats.average.map { NavigatorFormat.cell(.double($0)) },
                             distribution: stats.distribution.map { ProfileBucket(label: label($0.value), count: $0.count) })
    }
}

extension QueryEditorState {
    /// Liệt kê truy vấn đã có trong file (`Partition.QueryDefinition` của mỗi bảng, FR-014). Bước đọc từ file bị khoá: kết quả của chúng
    /// là bảng đang có trong mô hình (`tableData`), nên bước người dùng thêm phía sau tính từ dữ liệu đó. `tableData` trả `nil` khi
    /// chưa có dữ liệu (xem trước báo thiếu nguồn).
    func addQueries(from metadata: ModelMetadata, tableData: @escaping @Sendable (String) -> TableData?) {
        for table in metadata.userTables {
            guard let text = metadata.partitionQueries[table.name], !text.isEmpty else { continue }
            // Enter Data (T028): M tự đủ dữ liệu nên MEngine tính được, không khoá, bánh răng bước Source mở lại lưới.
            if EnterDataTable(name: table.name, m: text) != nil {
                addQuery(Self.model(name: table.name, source: text, tableName: table.name, locked: false), base: nil)
                continue
            }
            let query = Self.model(name: table.name, source: text, tableName: table.name, locked: true)
            let name = table.name
            addQuery(query, baseLoader: { tableData(name) })
        }
        // Truy vấn không nạp (Enable load tắt) nằm ở bảng `Expression`; tham số (`IsParameterQuery`) giữ nguyên trong file, không đưa vào danh sách.
        for name in metadata.expressions {
            guard let text = metadata.expressionBodies[name], !text.isEmpty,
                  !metadata.userTables.contains(where: { $0.name == name }) else { continue }
            if let parsed = try? MParser.parse(text), Self.isParameter(parsed) {
                parameters[name] = (text, parsed)
                continue
            }
            var query = Self.model(name: name, source: text, tableName: nil, locked: false)
            query.enableLoad = false
            query.savedQueryName = name
            addQuery(query, base: nil)
        }
    }

    /// Biểu thức tham số của Desktop: `"giá trị" meta [IsParameterQuery = true, …]`.
    static func isParameter(_ expression: String) -> Bool {
        guard let parsed = try? MParser.parse(expression) else { return false }
        return isParameter(parsed)
    }

    private static func isParameter(_ expression: MExpression) -> Bool {
        switch expression {
        case .binary(.meta, _, .record(let fields)):
            return fields.contains { $0.name == "IsParameterQuery" && $0.value == .logical(true) }
        case .letIn(let bindings, let result):
            if case .identifier(let name, _) = result, let binding = bindings.first(where: { $0.name == name }) {
                return isParameter(binding.value)
            }
            return isParameter(result)
        default:
            return false
        }
    }
}
