// Phase K1-04 & K5-01..K5-04: nhận dạng & sửa bước bằng bánh răng, hàm tuỳ chỉnh, Merge/Append as New, Column From Examples.

import ColumnStore
import Foundation
import MEngine

// MARK: - K1-04: Đọc ngược bước M và thay bước (Bánh răng)

extension QueryEditorState {
    /// Đọc ngược bước tại `index` thành `StepCommand` để bánh răng mở đúng hộp thoại điền sẵn; trả `nil` khi M không nhận ra.
    public func command(ofStep index: Int) -> StepCommand? {
        guard let query = selectedQuery, query.steps.indices.contains(index) else { return nil }
        guard let match = StepFactory.recognizeAt(query.mquery.steps, index: index, currentQuery: query.name) else { return nil }
        // Bổ sung tên tham số thật cho lệnh gọi hàm tuỳ chỉnh nếu tìm thấy truy vấn hàm.
        if case .invokeFunction(let name, let function, let args) = match.command,
           let fnQuery = queries.first(where: { $0.name.caseInsensitiveCompare(function) == .orderedSame }),
           let paramNames = functionParameterNames(of: fnQuery.id) {
            let enriched = args.enumerated().map { idx, arg in
                FunctionArgument(parameter: idx < paramNames.count ? paramNames[idx] : arg.parameter, value: arg.value)
            }
            return .invokeFunction(name: name, function: function, arguments: enriched)
        }
        return match.command
    }

    /// Thay bước (hoặc cặp bước đi kèm như Split + Changed Type) tại `index` bằng `command`, giữ các bước sau nối lại đúng.
    @discardableResult
    public func replaceStep(at index: Int, with command: StepCommand) -> String? {
        guard let queryIndex = queries.firstIndex(where: { $0.id == selectedQueryID }) else {
            return biN("Chưa có truy vấn nào được chọn.", "No query is selected.")
        }
        var query = queries[queryIndex]
        guard query.steps.indices.contains(index), index > 0 else {
            return biN("Không thể thay bước này.", "This step can't be replaced.")
        }
        if let reason = lockedReason(query, index) { return reason }

        let oldSpan = StepFactory.recognizeAt(query.mquery.steps, index: index, currentQuery: query.name)?.span ?? 1
        let endIndex = min(index + oldSpan, query.steps.count)
        let previousName = query.steps[index - 1].name
        let lastReplacedName = query.steps[endIndex - 1].name
        let keptComments = query.steps[index].stepDescription

        var remainingNames = Set(query.steps.prefix(index).map(\.name))
        if endIndex < query.steps.count {
            remainingNames.formUnion(query.steps[endIndex...].map(\.name))
        }
        var replacement = StepFactory.steps(for: command, after: previousName, existingNames: remainingNames, currentQuery: query.name)
        guard !replacement.isEmpty else {
            return biN("Lệnh này chưa cài.", "This command is not implemented yet.")
        }
        // Giữ nguyên tên bước cũ khi số bước thay bằng 1 và tên cũ không trùng, để tham chiếu phía sau ổn định.
        let originalFirstName = query.steps[index].name
        if replacement.count == 1 && !remainingNames.contains(originalFirstName) {
            replacement[0].name = originalFirstName
        }
        replacement[0].comment = keptComments

        let newQuerySteps = replacement.map {
            QueryStep(name: $0.name, expression: $0.expression, kind: StepKind.custom, stepDescription: $0.comment)
        }
        let newLastName = newQuerySteps.last!.name
        var tail = Array(query.steps[endIndex...])
        if newLastName != lastReplacedName {
            for k in tail.indices {
                tail[k].expression = MQuery.renameReference(in: tail[k].expression, from: lastReplacedName, to: newLastName)
            }
        }
        if index < query.lockedStepCount { query.lockedStepCount = 0 }
        query.steps = Array(query.steps.prefix(index)) + newQuerySteps + tail
        commit(query, at: queryIndex, select: index + newQuerySteps.count - 1)
        return nil
    }
}

// MARK: - K5-02: Create Function & Invoke Custom Function

extension QueryEditorState {
    /// Tạo truy vấn hàm M từ truy vấn mẫu `queryID` với danh sách tham số (mỗi tham số thay tham chiếu `sourceQuery` bằng tên tham số).
    @discardableResult
    public func createFunction(from queryID: UUID, name: String,
                               parameters: [QueryFunctionParameter]) -> Result<UUID, QueryEditError> {
        guard let sourceIndex = queries.firstIndex(where: { $0.id == queryID }) else {
            return .failure(.rejected(biN("Không có truy vấn nguồn.", "Source query does not exist.")))
        }
        let validName: String
        switch validateNewQueryName(name) {
        case .success(let n): validName = n
        case .failure(let err): return .failure(err)
        }
        var seenParams = Set<String>()
        for param in parameters {
            let pName = param.name.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !pName.isEmpty else {
                return .failure(.rejected(biN("Tên tham số hàm không được để trống.", "Function parameter name can't be empty.")))
            }
            guard seenParams.insert(pName.lowercased()).inserted else {
                return .failure(.rejected(biN("Trùng tên tham số \"\(pName)\".", "Duplicate parameter name \"\(pName)\".")))
            }
        }

        let sourceQuery = queries[sourceIndex]
        var bodySteps = sourceQuery.mquery.steps
        for param in parameters {
            let pName = param.name.trimmingCharacters(in: .whitespacesAndNewlines)
            let pRef = MQuery.reference(to: pName)
            let srcRef = param.sourceQuery.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !srcRef.isEmpty else { continue }
            for k in bodySteps.indices {
                bodySteps[k].expression = MQuery.renameReference(in: bodySteps[k].expression, from: srcRef, to: pRef)
            }
        }
        let innerBody = MQuery(steps: bodySteps, resultName: bodySteps.last?.name ?? "Source").source
        let paramSignature = parameters
            .map { "\(MQuery.reference(to: $0.name.trimmingCharacters(in: .whitespacesAndNewlines))) as any" }
            .joined(separator: ", ")
        let lambdaExpr = "(\(paramSignature)) => \(innerBody)"

        let fnQuery = QueryModel(
            name: validName,
            steps: [QueryStep(name: "Source", expression: lambdaExpr, kind: StepKind.source)],
            enableLoad: false,
            lockedStepCount: 0,
            groupID: sourceQuery.groupID,
            includeInRefresh: false
        )
        pushUndoSnapshot()
        queries.insert(fnQuery, at: sourceIndex + 1)
        queryMetadataDirty = true
        hasPendingChanges = true
        selectQuery(fnQuery.id)
        return .success(fnQuery.id)
    }

    /// Danh sách tên tham số nếu truy vấn là một hàm M (`(p1, p2) => …` hoặc `let Source = (p1, p2) => … in Source`); `nil` nếu không phải hàm.
    public func functionParameterNames(of queryID: UUID) -> [String]? {
        guard let query = queries.first(where: { $0.id == queryID }) else { return nil }
        return Self.parseFunctionParameterNames(from: query)
    }

    static func parseFunctionParameterNames(from query: QueryModel) -> [String]? {
        if let last = query.steps.last,
           let parsed = try? MParser.parse(last.expression),
           case .function(let params, _, _) = parsed {
            return params.map(\.name)
        }
        if let parsed = try? MParser.parse(query.source) {
            switch parsed {
            case .function(let params, _, _):
                return params.map(\.name)
            case .letIn(let bindings, .identifier(let resultName, _)):
                if let b = bindings.first(where: { $0.name == resultName }),
                   case .function(let params, _, _) = b.value {
                    return params.map(\.name)
                }
            default:
                break
            }
        }
        return nil
    }

    /// Thêm bước gọi hàm tuỳ chỉnh trên từng dòng (`Table.AddColumn(Prev, name, each Func(args...))`).
    @discardableResult
    public func invokeFunction(name: String, function: String,
                               arguments: [FunctionArgument],
                               confirmInsert: Bool = false) -> StepCommandOutcome {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty else {
            return .rejected(biN("Tên cột mới không được để trống.", "The new column name can't be empty."))
        }
        guard let fnQuery = queries.first(where: { $0.name.caseInsensitiveCompare(function) == .orderedSame }),
              let paramNames = functionParameterNames(of: fnQuery.id) else {
            return .rejected(biN("Không tìm thấy truy vấn hàm \"\(function)\".", "Function query \"\(function)\" was not found."))
        }
        // Sắp đối số theo thứ tự khai báo của hàm (nếu có khớp tên tham số).
        var orderedArgs: [FunctionArgument] = []
        if !paramNames.isEmpty {
            for (idx, pName) in paramNames.enumerated() {
                if let matched = arguments.first(where: { $0.parameter.caseInsensitiveCompare(pName) == .orderedSame }) {
                    orderedArgs.append(matched)
                } else if idx < arguments.count {
                    orderedArgs.append(arguments[idx])
                } else {
                    orderedArgs.append(FunctionArgument(parameter: pName, value: .literal(.null)))
                }
            }
        } else {
            orderedArgs = arguments
        }
        return perform(.invokeFunction(name: trimmedName, function: fnQuery.name, arguments: orderedArgs), confirmInsert: confirmInsert)
    }
}

// MARK: - K5-03: Merge as New & Append as New

extension QueryEditorState {
    /// Tạo truy vấn mới bằng `Table.NestedJoin` (hoặc `Table.FuzzyNestedJoin` khi `fuzzy != nil`).
    @discardableResult
    public func mergeAsNew(name: String? = nil, leftQuery: UUID, rightQuery: UUID,
                           leftKeys: [String], rightKeys: [String], kind: JoinChoice,
                           newColumn: String, fuzzy: FuzzyMergeOptions? = nil) -> Result<UUID, QueryEditError> {
        guard let left = queries.first(where: { $0.id == leftQuery }),
              let right = queries.first(where: { $0.id == rightQuery }) else {
            return .failure(.rejected(biN("Không tìm thấy truy vấn cần gộp.", "Query to merge was not found.")))
        }
        guard !leftKeys.isEmpty, leftKeys.count == rightKeys.count else {
            return .failure(.rejected(biN("Số cột khoá của hai bảng phải bằng nhau và khác 0.", "Both tables must select the same non-empty key columns.")))
        }
        let colName = newColumn.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !colName.isEmpty else {
            return .failure(.rejected(biN("Tên cột kết quả không được để trống.", "The new column name can't be empty.")))
        }
        if let fuzzy, (!fuzzy.threshold.isFinite || fuzzy.threshold < 0.0 || fuzzy.threshold > 1.0) {
            return .failure(.rejected(biN("Ngưỡng khớp mờ phải nằm trong 0 đến 1.", "Fuzzy matching threshold must be between 0 and 1.")))
        }
        let finalName: String
        if let requested = name {
            switch validateNewQueryName(requested) {
            case .success(let valid): finalName = valid
            case .failure(let err): return .failure(err)
            }
        } else {
            finalName = uniqueQueryName(base: "Merge1", numberedSuffix: false)
        }
        let generated = StepFactory.steps(
            for: .merge(otherQuery: right.name, leftKeys: leftKeys, rightKeys: rightKeys, kind: kind, newColumn: colName, fuzzy: fuzzy),
            after: left.name,
            existingNames: [],
            currentQuery: finalName
        )
        guard let first = generated.first else {
            return .failure(.rejected(biN("Không sinh được biểu thức gộp.", "Couldn't generate merge expression.")))
        }
        let merged = QueryModel(
            name: finalName,
            steps: [QueryStep(name: "Source", expression: first.expression, kind: StepKind.source)],
            enableLoad: true,
            lockedStepCount: 0,
            groupID: left.groupID
        )
        pushUndoSnapshot()
        queries.append(merged)
        queryMetadataDirty = true
        hasPendingChanges = true
        selectQuery(merged.id)
        return .success(merged.id)
    }

    /// Tạo truy vấn mới bằng `Table.Combine({Q1, Q2, ...})`, giữ nguyên thứ tự và lặp của danh sách truy vấn.
    @discardableResult
    public func appendAsNew(name: String? = nil, queries queryIDs: [UUID]) -> Result<UUID, QueryEditError> {
        guard queryIDs.count >= 2 else {
            return .failure(.rejected(biN("Cần ít nhất hai truy vấn để nối.", "Select at least two queries to append.")))
        }
        var refs: [String] = []
        var firstGroup: UUID? = nil
        for (idx, qid) in queryIDs.enumerated() {
            guard let q = queries.first(where: { $0.id == qid }) else {
                return .failure(.rejected(biN("Không tìm thấy một truy vấn trong danh sách nối.", "A query in the append list was not found.")))
            }
            if idx == 0 { firstGroup = q.groupID }
            refs.append(MQuery.reference(to: q.name))
        }
        let finalName: String
        if let requested = name {
            switch validateNewQueryName(requested) {
            case .success(let valid): finalName = valid
            case .failure(let err): return .failure(err)
            }
        } else {
            finalName = uniqueQueryName(base: "Append1", numberedSuffix: false)
        }
        let expr = "Table.Combine({\(refs.joined(separator: ", "))})"
        let appended = QueryModel(
            name: finalName,
            steps: [QueryStep(name: "Source", expression: expr, kind: StepKind.source)],
            enableLoad: true,
            lockedStepCount: 0,
            groupID: firstGroup
        )
        pushUndoSnapshot()
        queries.append(appended)
        queryMetadataDirty = true
        hasPendingChanges = true
        selectQuery(appended.id)
        return .success(appended.id)
    }
}

// MARK: - K5-04: Column From Examples

extension QueryEditorState {
    /// Suy ra biểu thức M một dòng cho `addCustomColumn` từ các ví dụ người dùng nhập trên preview của bước đang chọn.
    /// Trả `nil` nếu không tìm thấy công thức duy nhất khớp mọi ví dụ hoặc tác vụ bị huỷ.
    public func suggestFromExamples(columns: [String], examples: [ColumnExample]) async -> String? {
        guard let table = preview, !examples.isEmpty else { return nil }
        let inputs = examples.map { ColumnExampleInput(row: $0.row, result: $0.result) }
        return await Task.detached(priority: .userInitiated) {
            await ColumnFromExamplesSynthesizer.synthesize(in: table, columns: columns, examples: inputs)
        }.value
    }
}
