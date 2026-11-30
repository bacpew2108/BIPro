import ColumnStore
import Foundation
import MEngine

public enum StepEditability: Equatable, Sendable {
    case editable
    case locked(reason: String)
}

public struct DistinctValues: Sendable, Equatable {
    public let values: [StoredValue]
    public let isComplete: Bool

    public init(values: [StoredValue], isComplete: Bool) {
        self.values = values
        self.isComplete = isComplete
    }
}

// MARK: - Phase K Đợt 3 (K1 + K5) Contracts

public enum QueryEditError: LocalizedError, Sendable, Equatable {
    case rejected(String)
    case hasDependents([String])

    public var errorDescription: String? {
        switch self {
        case .rejected(let msg): msg
        case .hasDependents(let names):
            biN("Đang được tham chiếu bởi: \(names.joined(separator: ", ")).",
                "Referenced by: \(names.joined(separator: ", ")).")
        }
    }
}

public struct QueryGroup: Identifiable, Sendable, Equatable {
    public let id: UUID
    public var name: String
    public var description: String
    public var parentID: UUID?

    public init(id: UUID = UUID(), name: String, description: String = "", parentID: UUID? = nil) {
        self.id = id
        self.name = name
        self.description = description
        self.parentID = parentID
    }
}

public struct QueryProperties: Sendable, Equatable {
    public var description: String
    public var enableLoad: Bool
    public var includeInRefresh: Bool

    public init(description: String = "", enableLoad: Bool = true, includeInRefresh: Bool = true) {
        self.description = description
        self.enableLoad = enableLoad
        self.includeInRefresh = includeInRefresh
    }
}

public struct QueryFunctionParameter: Sendable, Equatable {
    public var name: String
    public var sourceQuery: String

    public init(name: String, sourceQuery: String) {
        self.name = name
        self.sourceQuery = sourceQuery
    }
}

public struct ColumnExample: Sendable, Equatable {
    public let row: Int
    public let result: MLiteral

    public init(row: Int, result: MLiteral) {
        self.row = row
        self.result = result
    }
}

// MARK: - Đợt 1 API

extension QueryEditorState {
    /// Khả năng chỉnh sửa của bước đang chọn.
    public func stepEditability(at index: Int) -> StepEditability {
        guard let query = selectedQuery, query.steps.indices.contains(index) else {
            return .locked(reason: biN("Không có bước này.", "There is no such step."))
        }
        if let reason = lockedReason(query, index) {
            return .locked(reason: reason)
        }
        return .editable
    }

    /// Sao chép tới bước đang chọn và thêm bước Drill Down vào truy vấn mới.
    @discardableResult
    public func addQueryFromDrillDown(column: String, row: Int?) -> String? {
        createDrillDownQuery(column: column, row: row)
    }

    /// Đọc từ kết quả đầy đủ của bước chọn. Huỷ khi bỏ yêu cầu hoặc khi đổi bước.
    public func distinctValues(column: String, limit: Int) async -> DistinctValues? {
        await loadDistinctValues(column: column, limit: limit)
    }

    /// Phase K3-01 (Hợp đồng Đợt 2): dò kiểu dữ liệu cho danh sách cột theo thứ tự yêu cầu ở bước đang chọn.
    /// Trả `nil` nếu bị huỷ hoặc không có bảng xem trước. Cột toàn `null` nhận `.any`.
    public func detectedColumnTypes(columns: [String]) async -> [ColumnTypeChange]? {
        if Task.isCancelled { return nil }
        guard !columns.isEmpty else { return [] }
        let table: TableData
        if let current = preview {
            table = current
        } else if let query = selectedQuery {
            let stepIdx = selectedStepIndex ?? max(0, query.steps.count - 1)
            await previewSettled()
            if Task.isCancelled { return nil }
            guard selectedQueryID == query.id, (selectedStepIndex ?? max(0, query.steps.count - 1)) == stepIdx,
                  let settled = preview else { return nil }
            table = settled
        } else {
            return nil
        }
        return Self.inferColumnTypes(in: table, columns: columns)
    }

    static func inferColumnTypes(in table: TableData, columns: [String]) -> [ColumnTypeChange] {
        let sampleLimit = min(table.rowCount, 200)
        var changes: [ColumnTypeChange] = []
        changes.reserveCapacity(columns.count)
        for name in columns {
            guard let colIdx = table.index(ofColumn: name) else { continue }
            let col = table.columns[colIdx]
            let detected = inferColumnType(table: table, columnIndex: colIdx, column: col, sampleLimit: sampleLimit)
            changes.append(ColumnTypeChange(column: name, type: detected))
        }
        return changes
    }

    private static func inferColumnType(table: TableData, columnIndex: Int, column: TableColumn, sampleLimit: Int) -> MColumnType {
        var nonNullValues: [MValue] = []
        for row in 0..<sampleLimit {
            if table.error(row: row, column: columnIndex) != nil { continue }
            let val = MTables.cell(table, row: row, column: columnIndex)
            if case .null = val { continue }
            nonNullValues.append(val)
        }
        guard !nonNullValues.isEmpty else { return .any }

        // Kiểm tra giá trị đã có kiểu rõ ràng (không phải chuỗi).
        if nonNullValues.allSatisfy({ if case .logical = $0 { return true } else { return false } }) { return .logical }
        if nonNullValues.allSatisfy({ if case .date = $0 { return true } else { return false } }) { return .date }
        if nonNullValues.allSatisfy({ if case .time = $0 { return true } else { return false } }) { return .time }
        if nonNullValues.allSatisfy({ if case .duration = $0 { return true } else { return false } }) { return .duration }
        if nonNullValues.allSatisfy({ if case .dateTimeZone = $0 { return true } else { return false } }) { return .dateTimeZone }
        if nonNullValues.allSatisfy({ if case .binary = $0 { return true } else { return false } }) { return .binary }
        if nonNullValues.allSatisfy({ if case .dateTime = $0 { return true } else { return false } }) {
            return column.sourceType == .date ? .date : .dateTime
        }
        if nonNullValues.allSatisfy({
            switch $0 { case .number, .currency: return true; default: return false }
        }) {
            let allWhole = nonNullValues.allSatisfy { v in
                if case .number(let d) = v { return d.isFinite && d == d.rounded() && abs(d) < 9.2e18 }
                return false
            }
            if column.data.type == .currency { return .fixedDecimal }
            return allWhole ? .wholeNumber : .decimal
        }

        // Nếu cột là văn bản (hoặc hỗn hợp), dò theo thứ tự Desktop (`EngineTextTypeDetector`):
        // logical → wholeNumber → decimal → date → dateTimeZone → dateTime → time → text.
        var texts: [String] = []
        for v in nonNullValues {
            switch v {
            case .text(let s):
                let trimmed = s.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty { texts.append(trimmed) }
            default:
                // Trộn chuỗi với kiểu khác → text (khớp cột Mixed trên Desktop).
                return .text
            }
        }
        guard !texts.isEmpty else { return .text }

        if texts.allSatisfy({ let l = $0.lowercased(); return l == "true" || l == "false" }) {
            return .logical
        }
        if texts.allSatisfy({ Int64($0.replacingOccurrences(of: ",", with: "")) != nil }) {
            return .wholeNumber
        }
        if texts.allSatisfy({
            let clean = $0.replacingOccurrences(of: ",", with: "")
            return Double(clean)?.isFinite == true
        }) {
            return .decimal
        }
        func matches(_ text: String, _ pattern: String) -> Bool {
            text.range(of: pattern, options: .regularExpression) != nil
        }
        if texts.allSatisfy({ matches($0, #"^\d{4}[-/]\d{1,2}[-/]\d{1,2}$"#) || matches($0, #"^\d{1,2}/\d{1,2}/\d{4}$"#) }) {
            return .date
        }
        if texts.allSatisfy({ matches($0, #"^\d{4}-\d{2}-\d{2}[T ]\d{2}:\d{2}(:\d{2}(\.\d+)?)?(Z|[+-]\d{2}:\d{2})$"#) }) {
            return .dateTimeZone
        }
        if texts.allSatisfy({ matches($0, #"^\d{4}[-/]\d{1,2}[-/]\d{1,2}[T ]\d{1,2}:\d{2}(:\d{2}(\.\d+)?)?$"#) }) {
            return .dateTime
        }
        if texts.allSatisfy({ matches($0, #"^\d{1,2}:\d{2}(:\d{2}(\.\d+)?)?$"#) }) {
            return .time
        }
        return .text
    }
}

// MARK: - K1-01 & K1-02: Truy vấn, Nhóm thư mục, Thuộc tính

extension QueryEditorState {
    func uniqueQueryName(base: String, numberedSuffix: Bool = false) -> String {
        let taken = Set(queries.map { $0.name.lowercased() }).union(parameterNames.map { $0.lowercased() })
        if !numberedSuffix && !taken.contains(base.lowercased()) {
            return base
        }
        if numberedSuffix {
            var n = 2
            while true {
                let candidate = "\(base) (\(n))"
                if !taken.contains(candidate.lowercased()) { return candidate }
                n += 1
            }
        }
        var n = 1
        while true {
            let candidate = "\(base)\(n)"
            if !taken.contains(candidate.lowercased()) { return candidate }
            n += 1
        }
    }

    func validateNewQueryName(_ raw: String, ignoring id: UUID? = nil) -> Result<String, QueryEditError> {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return .failure(.rejected(biN("Tên truy vấn không được để trống.", "The query name can't be empty.")))
        }
        let lower = trimmed.lowercased()
        if parameterNames.contains(where: { $0.lowercased() == lower }) {
            return .failure(.rejected(biN("Tên truy vấn trùng với tham số \"\(trimmed)\".", "The query name conflicts with parameter \"\(trimmed)\".")))
        }
        if queries.contains(where: { $0.id != id && $0.name.lowercased() == lower }) {
            return .failure(.rejected(biN("Đã có truy vấn tên \"\(trimmed)\".", "A query named \"\(trimmed)\" already exists.")))
        }
        return .success(trimmed)
    }

    /// Các truy vấn khác đang tham chiếu tới `queryName`.
    public func dependentQueryNames(of queryName: String, excluding id: UUID) -> [String] {
        var result: [String] = []
        for other in queries where other.id != id {
            let refs = QueryDependencies.references(of: other.mquery, among: [queryName])
            if refs.contains(queryName) {
                result.append(other.name)
            }
        }
        return result
    }

    /// Tạo truy vấn trống (Desktop: `Query1`, `let Source = "" in Source`).
    @discardableResult
    public func newBlankQuery(name: String? = nil) -> Result<UUID, QueryEditError> {
        let finalName: String
        if let requested = name {
            switch validateNewQueryName(requested) {
            case .success(let valid): finalName = valid
            case .failure(let err): return .failure(err)
            }
        } else {
            finalName = uniqueQueryName(base: "Query", numberedSuffix: false)
            // Nếu "Query" chưa tồn tại nhưng Desktop luôn dùng "Query1", "Query2"...
            let desktopName = finalName == "Query" ? uniqueQueryName(base: "Query1", numberedSuffix: false) : finalName
            return insertBlankQuery(named: desktopName)
        }
        return insertBlankQuery(named: finalName)
    }

    private func insertBlankQuery(named finalName: String) -> Result<UUID, QueryEditError> {
        let step = QueryStep(name: "Source", expression: "\"\"", kind: StepKind.source)
        let query = QueryModel(name: finalName, steps: [step], enableLoad: true, lockedStepCount: 0,
                               groupID: selectedQuery?.groupID)
        pushUndoSnapshot()
        queries.append(query)
        queryMetadataDirty = true
        hasPendingChanges = true
        selectQuery(query.id)
        return .success(query.id)
    }

    /// Xoá truy vấn; từ chối nếu còn truy vấn khác tham chiếu tới nó.
    @discardableResult
    public func deleteQuery(_ id: UUID) -> Result<Void, QueryEditError> {
        guard let index = queries.firstIndex(where: { $0.id == id }) else {
            return .failure(.rejected(biN("Không có truy vấn này.", "There is no such query.")))
        }
        let target = queries[index]
        let dependents = dependentQueryNames(of: target.name, excluding: id)
        if !dependents.isEmpty {
            return .failure(.hasDependents(dependents))
        }
        pushUndoSnapshot()
        queries.remove(at: index)
        if let loaded = target.loadedTableName, !deletedLoadedTables.contains(loaded) {
            deletedLoadedTables.append(loaded)
        }
        if let saved = target.savedQueryName, !deletedSavedQueries.contains(saved) {
            deletedSavedQueries.append(saved)
        }
        queryMetadataDirty = true
        hasPendingChanges = true
        if selectedQueryID == id {
            if queries.isEmpty {
                selectedQueryID = nil
                selectedStepIndex = nil
                preview = nil
                profiles = []
                errorMessage = nil
            } else {
                let nextIdx = min(index, queries.count - 1)
                selectQuery(queries[nextIdx].id)
            }
        } else {
            triggerRefreshAfterEdit()
        }
        return .success(())
    }

    /// Nhân bản truy vấn (Desktop: `<Name> (2)`, giữ nguyên mã M và nhóm).
    @discardableResult
    public func duplicateQuery(_ id: UUID) -> Result<UUID, QueryEditError> {
        guard let index = queries.firstIndex(where: { $0.id == id }) else {
            return .failure(.rejected(biN("Không có truy vấn này.", "There is no such query.")))
        }
        let original = queries[index]
        let copyName = uniqueQueryName(base: original.name, numberedSuffix: true)
        let copiedSteps = original.steps.map {
            QueryStep(name: $0.name, expression: $0.expression, kind: $0.kind, stepDescription: $0.stepDescription)
        }
        let copy = QueryModel(
            name: copyName,
            steps: copiedSteps,
            enableLoad: original.enableLoad,
            lockedStepCount: original.lockedStepCount,
            loadedTableName: nil,
            appliedSource: nil,
            groupID: original.groupID,
            queryDescription: original.queryDescription,
            includeInRefresh: original.includeInRefresh
        )
        pushUndoSnapshot()
        if copy.lockedStepCount > 0 {
            bases[copy.id] = bases[original.id]
            baseLoaders[copy.id] = baseLoaders[original.id]
            baseTasks[copy.id] = baseTasks[original.id]
        }
        queries.insert(copy, at: index + 1)
        queryMetadataDirty = true
        hasPendingChanges = true
        selectQuery(copy.id)
        return .success(copy.id)
    }

    /// Tham chiếu truy vấn (Desktop: `Source = <Ref>`, cùng nhóm thư mục).
    @discardableResult
    public func referenceQuery(_ id: UUID) -> Result<UUID, QueryEditError> {
        guard let index = queries.firstIndex(where: { $0.id == id }) else {
            return .failure(.rejected(biN("Không có truy vấn này.", "There is no such query.")))
        }
        let original = queries[index]
        let refName = uniqueQueryName(base: original.name, numberedSuffix: true)
        let expr = MQuery.reference(to: original.name)
        let copy = QueryModel(
            name: refName,
            steps: [QueryStep(name: "Source", expression: expr, kind: StepKind.source)],
            enableLoad: true,
            lockedStepCount: 0,
            groupID: original.groupID
        )
        pushUndoSnapshot()
        queries.insert(copy, at: index + 1)
        queryMetadataDirty = true
        hasPendingChanges = true
        selectQuery(copy.id)
        return .success(copy.id)
    }

    /// Di chuyển truy vấn tới vị trí `index` (tính từ 0 theo thứ tự sau khi di chuyển).
    @discardableResult
    public func moveQuery(_ id: UUID, to index: Int) -> Result<Void, QueryEditError> {
        guard let from = queries.firstIndex(where: { $0.id == id }) else {
            return .failure(.rejected(biN("Không có truy vấn này.", "There is no such query.")))
        }
        guard index >= 0 && index < queries.count else {
            return .failure(.rejected(biN("Vị trí di chuyển không hợp lệ.", "Invalid destination index.")))
        }
        if from == index { return .success(()) }
        pushUndoSnapshot()
        let item = queries.remove(at: from)
        queries.insert(item, at: index)
        queryMetadataDirty = true
        hasPendingChanges = true
        return .success(())
    }

    // MARK: Nhóm thư mục (QueryGroup)

    /// Tạo nhóm thư mục mới (hỗ trợ nhóm con qua `parentID`).
    @discardableResult
    public func createQueryGroup(name: String, parentID: UUID? = nil) -> Result<UUID, QueryEditError> {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !trimmed.contains("\\") else {
            return .failure(.rejected(biN("Tên nhóm không được trống hoặc chứa ký tự '\\'.", "Group name can't be empty or contain '\\'.")))
        }
        if let parentID, !queryGroups.contains(where: { $0.id == parentID }) {
            return .failure(.rejected(biN("Nhóm cha không tồn tại.", "Parent group does not exist.")))
        }
        if queryGroups.contains(where: { $0.parentID == parentID && $0.name.lowercased() == trimmed.lowercased() }) {
            return .failure(.rejected(biN("Đã có nhóm tên \"\(trimmed)\" ở cùng cấp.", "A group named \"\(trimmed)\" already exists at this level.")))
        }
        let group = QueryGroup(name: trimmed, description: "", parentID: parentID)
        pushUndoSnapshot()
        queryGroups.append(group)
        queryMetadataDirty = true
        hasPendingChanges = true
        return .success(group.id)
    }

    /// Đổi tên nhóm thư mục.
    @discardableResult
    public func renameQueryGroup(_ id: UUID, to name: String) -> Result<Void, QueryEditError> {
        guard let idx = queryGroups.firstIndex(where: { $0.id == id }) else {
            return .failure(.rejected(biN("Không có nhóm này.", "There is no such group.")))
        }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !trimmed.contains("\\") else {
            return .failure(.rejected(biN("Tên nhóm không được trống hoặc chứa ký tự '\\'.", "Group name can't be empty or contain '\\'.")))
        }
        let parent = queryGroups[idx].parentID
        if queryGroups.contains(where: { $0.id != id && $0.parentID == parent && $0.name.lowercased() == trimmed.lowercased() }) {
            return .failure(.rejected(biN("Đã có nhóm tên \"\(trimmed)\" ở cùng cấp.", "A group named \"\(trimmed)\" already exists at this level.")))
        }
        if queryGroups[idx].name == trimmed { return .success(()) }
        pushUndoSnapshot()
        queryGroups[idx].name = trimmed
        queryMetadataDirty = true
        hasPendingChanges = true
        return .success(())
    }

    /// Cập nhật tên và mô tả nhóm thư mục (hộp Query Group Properties).
    @discardableResult
    public func setQueryGroupProperties(_ id: UUID, name: String, description: String) -> Result<Void, QueryEditError> {
        guard let idx = queryGroups.firstIndex(where: { $0.id == id }) else {
            return .failure(.rejected(biN("Không có nhóm này.", "There is no such group.")))
        }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !trimmed.contains("\\") else {
            return .failure(.rejected(biN("Tên nhóm không được trống hoặc chứa ký tự '\\'.", "Group name can't be empty or contain '\\'.")))
        }
        let parent = queryGroups[idx].parentID
        if queryGroups.contains(where: { $0.id != id && $0.parentID == parent && $0.name.lowercased() == trimmed.lowercased() }) {
            return .failure(.rejected(biN("Đã có nhóm tên \"\(trimmed)\" ở cùng cấp.", "A group named \"\(trimmed)\" already exists at this level.")))
        }
        let desc = description.trimmingCharacters(in: .whitespacesAndNewlines)
        if queryGroups[idx].name == trimmed && queryGroups[idx].description == desc { return .success(()) }
        pushUndoSnapshot()
        queryGroups[idx].name = trimmed
        queryGroups[idx].description = desc
        queryMetadataDirty = true
        hasPendingChanges = true
        return .success(())
    }

    /// Xoá nhóm thư mục: giữ nguyên các truy vấn và nhóm con, đưa chúng về nhóm cha (`parentID`).
    @discardableResult
    public func deleteQueryGroup(_ id: UUID) -> Result<Void, QueryEditError> {
        guard let idx = queryGroups.firstIndex(where: { $0.id == id }) else {
            return .failure(.rejected(biN("Không có nhóm này.", "There is no such group.")))
        }
        let parentID = queryGroups[idx].parentID
        pushUndoSnapshot()
        queryGroups.remove(at: idx)
        for i in queryGroups.indices where queryGroups[i].parentID == id {
            queryGroups[i].parentID = parentID
        }
        for i in queries.indices where queries[i].groupID == id {
            queries[i].groupID = parentID
        }
        queryMetadataDirty = true
        hasPendingChanges = true
        return .success(())
    }

    /// Di chuyển truy vấn vào nhóm `groupID` (`nil` = cấp gốc).
    @discardableResult
    public func moveQuery(_ id: UUID, toGroup groupID: UUID?) -> Result<Void, QueryEditError> {
        guard let idx = queries.firstIndex(where: { $0.id == id }) else {
            return .failure(.rejected(biN("Không có truy vấn này.", "There is no such query.")))
        }
        if let groupID, !queryGroups.contains(where: { $0.id == groupID }) {
            return .failure(.rejected(biN("Nhóm đích không tồn tại.", "Target group does not exist.")))
        }
        if queries[idx].groupID == groupID { return .success(()) }
        pushUndoSnapshot()
        queries[idx].groupID = groupID
        queryMetadataDirty = true
        hasPendingChanges = true
        return .success(())
    }

    /// Đường dẫn phân cách bởi `\` của từng nhóm (`QueryGroup.Folder` trong PBIX).
    func groupFolderPaths() -> [UUID: String] {
        let byID = Dictionary(uniqueKeysWithValues: queryGroups.map { ($0.id, $0) })
        var cache: [UUID: String] = [:]
        func resolve(_ id: UUID, visited: Set<UUID> = []) -> String? {
            if let existing = cache[id] { return existing }
            guard !visited.contains(id), let group = byID[id] else { return nil }
            let path: String
            if let parent = group.parentID, let parentPath = resolve(parent, visited: visited.union([id])) {
                path = "\(parentPath)\\\(group.name)"
            } else {
                path = group.name
            }
            cache[id] = path
            return path
        }
        for group in queryGroups { _ = resolve(group.id) }
        return cache
    }

    // MARK: Thuộc tính truy vấn (Query Properties)

    public func queryProperties(of id: UUID) -> QueryProperties? {
        guard let query = queries.first(where: { $0.id == id }) else { return nil }
        return QueryProperties(
            description: query.queryDescription,
            enableLoad: query.enableLoad,
            includeInRefresh: query.enableLoad ? query.includeInRefresh : false
        )
    }

    @discardableResult
    public func setQueryProperties(_ properties: QueryProperties, for id: UUID) -> Result<Void, QueryEditError> {
        guard let idx = queries.firstIndex(where: { $0.id == id }) else {
            return .failure(.rejected(biN("Không có truy vấn này.", "There is no such query.")))
        }
        let isFunc = functionParameterNames(of: id) != nil
        if isFunc && properties.enableLoad {
            return .failure(.rejected(biN("Truy vấn hàm không thể bật tải vào mô hình.", "Function queries can't enable load to the model.")))
        }
        let effectiveInclude = properties.enableLoad ? properties.includeInRefresh : false
        let current = queries[idx]
        if current.queryDescription == properties.description &&
           current.enableLoad == properties.enableLoad &&
           current.includeInRefresh == effectiveInclude {
            return .success(())
        }
        pushUndoSnapshot()
        queries[idx].queryDescription = properties.description
        queries[idx].enableLoad = properties.enableLoad
        queries[idx].includeInRefresh = effectiveInclude
        queryMetadataDirty = true
        hasPendingChanges = true
        return .success(())
    }
}

// MARK: - K1-03: Applied Steps (Delete Until End, Insert Step After, Extract Previous, Step Description)

extension QueryEditorState {
    /// Kiểm tra xem xoá bước `index` có ảnh hưởng tới các bước phía sau (được tham chiếu trực tiếp) hay không.
    public func hasDependentSteps(after index: Int) -> Bool {
        guard let query = selectedQuery, query.steps.indices.contains(index), index + 1 < query.steps.count else { return false }
        let name = query.steps[index].name
        for k in (index + 1)..<query.steps.count {
            if let parsed = try? MParser.parse(query.steps[k].expression), parsed.externalNames.contains(name) {
                return true
            }
        }
        return false
    }

    /// Xoá từ bước `index` cho tới hết danh sách bước.
    @discardableResult
    public func deleteSteps(from index: Int) -> String? {
        guard let queryIndex = queries.firstIndex(where: { $0.id == selectedQueryID }) else {
            return biN("Chưa có truy vấn nào được chọn.", "No query is selected.")
        }
        var query = queries[queryIndex]
        guard query.steps.indices.contains(index) else {
            return biN("Không có bước này.", "There is no such step.")
        }
        if index == 0 {
            return biN("Không thể xoá hết mọi bước của truy vấn.", "Can't delete all steps of a query.")
        }
        if let reason = lockedReason(query, index) { return reason }
        if index < query.lockedStepCount { query.lockedStepCount = 0 }
        query.steps.removeSubrange(index...)
        commit(query, at: queryIndex, select: query.steps.count - 1)
        return nil
    }

    /// Chèn bước danh tính mới (`Custom1` = `<bước trước>`) ngay sau `index` để giao diện đưa tiêu điểm vào thanh công thức.
    @discardableResult
    public func insertStep(after index: Int) -> String? {
        guard let queryIndex = queries.firstIndex(where: { $0.id == selectedQueryID }) else {
            return biN("Chưa có truy vấn nào được chọn.", "No query is selected.")
        }
        var query = queries[queryIndex]
        guard query.steps.indices.contains(index) else {
            return biN("Không có bước này.", "There is no such step.")
        }
        if index + 1 < query.lockedStepCount, let reason = lockedReason(query, index) {
            return reason
        }
        let stepName = StepFactory.uniqueName("Custom1", existing: Set(query.steps.map(\.name)))
        let prevRef = MQuery.reference(to: query.steps[index].name)
        let newStep = MStep(name: stepName, expression: prevRef)
        if index + 1 < query.lockedStepCount { query.lockedStepCount = 0 }
        var mquery = query.mquery
        mquery.insert([newStep], afterStepAt: index)
        query = reshaped(query, from: mquery, newKinds: [stepName: StepKind.custom])
        commit(query, at: queryIndex, select: index + 1)
        return nil
    }

    /// Tách các bước `0..<index` thành truy vấn mới tên `name`, nối phần còn lại của truy vấn hiện tại vào `Source = <name>`.
    @discardableResult
    public func extractPrevious(before index: Int, name: String) -> Result<UUID, QueryEditError> {
        guard let queryIndex = queries.firstIndex(where: { $0.id == selectedQueryID }) else {
            return .failure(.rejected(biN("Chưa có truy vấn nào được chọn.", "No query is selected.")))
        }
        var current = queries[queryIndex]
        guard index > 0 && index < current.steps.count else {
            return .failure(.rejected(biN("Không thể tách bước đầu tiên.", "Can't extract previous steps before the first step.")))
        }
        if index < current.lockedStepCount, let reason = lockedReason(current, index - 1) {
            return .failure(.rejected(reason))
        }
        let validatedName: String
        switch validateNewQueryName(name) {
        case .success(let valid): validatedName = valid
        case .failure(let err): return .failure(err)
        }

        let extractedSteps = current.steps[0..<index].map {
            QueryStep(name: $0.name, expression: $0.expression, kind: $0.kind, stepDescription: $0.stepDescription)
        }
        let lastExtractedName = extractedSteps.last!.name
        let newQuery = QueryModel(
            name: validatedName,
            steps: extractedSteps,
            enableLoad: true,
            lockedStepCount: min(current.lockedStepCount, extractedSteps.count),
            groupID: current.groupID
        )

        var tailSteps = Array(current.steps[index...])
        let sourceName = StepFactory.uniqueName("Source", existing: Set(tailSteps.map(\.name)))
        let sourceStep = QueryStep(name: sourceName, expression: MQuery.reference(to: validatedName), kind: StepKind.source)
        for k in tailSteps.indices {
            tailSteps[k].expression = MQuery.renameReference(in: tailSteps[k].expression, from: lastExtractedName, to: sourceName)
        }
        current.steps = [sourceStep] + tailSteps
        current.lockedStepCount = 0

        pushUndoSnapshot()
        if newQuery.lockedStepCount > 0 {
            bases[newQuery.id] = bases[current.id]
            baseLoaders[newQuery.id] = baseLoaders[current.id]
            baseTasks[newQuery.id] = baseTasks[current.id]
        }
        queries[queryIndex] = current
        queries.insert(newQuery, at: queryIndex)
        queryMetadataDirty = true
        triggerRefreshAfterEdit(select: 1)
        return .success(newQuery.id)
    }

    /// Đặt mô tả bước (lưu thành chú thích M ngay trước bước; chuỗi rỗng xoá mô tả).
    @discardableResult
    public func setStepDescription(at index: Int, to text: String) -> String? {
        guard let queryIndex = queries.firstIndex(where: { $0.id == selectedQueryID }) else {
            return biN("Chưa có truy vấn nào được chọn.", "No query is selected.")
        }
        var query = queries[queryIndex]
        guard query.steps.indices.contains(index) else {
            return biN("Không có bước này.", "There is no such step.")
        }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let formatted = trimmed.isEmpty ? "" : MStep.formattedComment(from: trimmed)
        if query.steps[index].stepDescription == formatted { return nil }
        query.steps[index].stepDescription = formatted
        commit(query, at: queryIndex, select: index, preservesValues: true)
        return nil
    }
}
