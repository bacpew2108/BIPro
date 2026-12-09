// Phase F, T062: "Close & Apply" của Query Editor. Mỗi truy vấn bật "Enable load" mà chưa nạp hoặc đã sửa được đánh giá đủ (không cắt
// 1000 dòng) rồi thành `.addTable` (chưa có bảng) hoặc `.replaceTable` (đã nạp: quan hệ, measure, định dạng của cột còn lại được giữ);
// tắt "Enable load" cho truy vấn đã nạp thì `.dropTable`. Cả lần áp dụng là một bước ⌘Z chung với Phase D/E (FR-080) và tất cả hoặc không.
// Cột bị mất mà còn được dùng (quan hệ, measure, visual…) làm `replaceTable` bị từ chối kèm danh sách nơi dùng (FR-054, ModelMetadata+TableEdit).

import ColumnStore
import Foundation
import MEngine
import PBIXKit

extension QueryEditorState {
    /// Có truy vấn hoặc tham số nào cần đưa vào mô hình không (nút "Close & Apply" sáng, hộp "Pending changes").
    var hasUnappliedQueries: Bool {
        if !deletedLoadedTables.isEmpty || !deletedSavedQueries.isEmpty || !deletedSavedParameters.isEmpty || queryMetadataDirty {
            return true
        }
        if parameters.contains(where: { param in
            guard let entry = parameterEntries[param.id] else { return true }
            return entry.isModified || entry.savedName != param.name || entry.originalDescription != param.description
        }) {
            return true
        }
        return queries.contains { query in
            query.enableLoad ? (query.isModified || query.savedQueryName != nil) : (query.loadedTableName != nil || query.isModified)
        }
    }

    /// Áp dụng mọi truy vấn vào mô hình. Trả lý do (tiếng Việt) khi bị từ chối hoặc có truy vấn lỗi (không đổi gì), `nil` khi xong.
    @MainActor
    func closeAndApply(to editor: ModelEditor, existingTableNames: Set<String>,
                       cascadeRenameTable: ((_ oldName: String, _ newName: String) -> String?)? = nil) async -> String? {
        let pendingQueries = queries
        let parameters = parameterNames
        let reserved = Set(parameters.map { $0.lowercased() })
        if let conflict = pendingQueries.first(where: { reserved.contains($0.name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()) }) {
            return biN("Truy vấn \"\(conflict.name)\" trùng tên tham số.", "Query \"\(conflict.name)\" has the same name as a parameter.")
        }
        // V-3: bước sai cú pháp được giữ trong bản nháp nhưng không bao giờ ghi vào mô hình: Desktop không mở được cả tệp (D-1).
        // Bước đã lưu trong tệp do Desktop hoặc BI Pro ghi: không kiểm lại bằng bộ đọc M của BI Pro.
        for query in pendingQueries where query.isModified {
            for step in query.steps.dropFirst(query.lockedStepCount) {
                guard let detail = Self.syntaxError(in: step.expression) else { continue }
                return biN("Truy vấn \"\(query.name)\", bước \"\(step.name)\": \(detail)", "Query \"\(query.name)\", step \"\(step.name)\": \(detail)")
            }
        }
        var taken = existingTableNames
        for query in pendingQueries { if let name = query.loadedTableName { taken.remove(name) } }
        for dropped in deletedLoadedTables { taken.remove(dropped) }
        taken.formUnion(parameters)
        var loadedTables: [LoadedTable] = []
        var drops: [ModelEdit] = []
        var renames: [(old: String, new: String)] = []
        var queryEdits: [ModelEdit] = []
        var updates: [UUID: (tableName: String?, source: String, savedQueryName: String?)] = [:]
        var results: [UUID: TableData] = [:]
        let replayed = queriesWithChangedDependencies()

        for droppedTable in deletedLoadedTables {
            drops.append(.dropTable(name: droppedTable))
        }
        for droppedQuery in deletedSavedQueries {
            drops.append(.dropQuery(name: droppedQuery))
        }
        for droppedParam in deletedSavedParameters {
            drops.append(.dropQuery(name: droppedParam))
        }
        // Tham số thêm mới / sửa / đổi tên (K6-01): tham số chưa sửa không phát `setQuery` để giữ nguyên byte trong PBIX.
        // Đổi tên sửa dòng `Expression` tại chỗ (specs/024 R4): giữ `lineageTag` như Desktop.
        for param in self.parameters {
            guard let entry = parameterEntries[param.id] else { continue }
            if let oldSaved = entry.savedName, oldSaved != param.name {
                queryEdits.append(.setQuery(name: param.name, expression: entry.currentSource, previousName: oldSaved))
            } else if entry.savedName == nil || entry.isModified {
                queryEdits.append(.setQuery(name: param.name, expression: entry.currentSource))
            }
        }

        for query in pendingQueries {
            // Truy vấn từng lưu không nạp (dòng `Expression`): bỏ dòng cũ khi bật nạp lại. Đổi tên mà vẫn tắt nạp thì sửa dòng tại chỗ
            // (specs/024 R4).
            if let saved = query.savedQueryName, query.enableLoad { drops.append(.dropQuery(name: saved)) }
            if !query.enableLoad {
                if let name = query.loadedTableName { drops.append(.dropTable(name: name)) }
                if query.loadedTableName != nil || query.isModified || query.savedQueryName != query.name {
                    let previous = query.savedQueryName.flatMap { $0 != query.name ? $0 : nil }
                    queryEdits.append(.setQuery(name: query.name, expression: query.source, previousName: previous))
                    updates[query.id] = (nil, query.source, query.name)
                }
                continue
            }
            // Đổi tên truy vấn đã nạp (Phase K1-01): đổi tên bảng bằng Cascade Rename khi chỉ đổi tên hoặc trước khi thay dữ liệu.
            let renamedFrom: String?
            if let oldLoaded = query.loadedTableName, oldLoaded != query.name {
                renamedFrom = oldLoaded
                renames.append((old: oldLoaded, new: query.name))
            } else {
                renamedFrom = nil
            }
            let needsDataEval = query.appliedSource != query.source || query.dataChanged || query.savedQueryName != nil || replayed.contains(query.name)
            if !needsDataEval {
                if renamedFrom != nil {
                    updates[query.id] = (query.name, query.source, nil)
                }
                continue
            }
            let data: TableData
            let applyClock = ContinuousClock()
            let applyStart = applyClock.now
            do {
                data = try await evaluateFull(query, replaying: replayed)
                if isRecordingDiagnostics && diagnosticsOptions.includeApply {
                    let stepLabel = query.steps.last?.name ?? "Apply"
                    recordedDiagnosticRows.append(QueryDiagnosticRow(
                        queryID: query.id, queryName: query.name, stepName: "\(stepLabel) (Apply)",
                        duration: applyClock.now - applyStart, rowCount: data.rowCount, errorMessage: nil
                    ))
                }
            } catch {
                if isRecordingDiagnostics && diagnosticsOptions.includeApply {
                    let stepLabel = query.steps.last?.name ?? "Apply"
                    recordedDiagnosticRows.append(QueryDiagnosticRow(
                        queryID: query.id, queryName: query.name, stepName: "\(stepLabel) (Apply)",
                        duration: applyClock.now - applyStart, rowCount: nil, errorMessage: applyError(error, query: query)
                    ))
                }
                return applyError(error, query: query)
            }
            let targetName: String
            if let oldLoaded = query.loadedTableName {
                targetName = renamedFrom != nil ? query.name : oldLoaded
            } else {
                targetName = TableNaming.uniqueName(query.name, taken: taken)
            }
            taken.insert(targetName)
            loadedTables.append(LoadedTable(name: targetName, queryName: query.name, data: data,
                                            status: query.loadedTableName == nil ? .new : .replaced, queryText: query.source))
            updates[query.id] = (targetName, query.source, nil)
            results[query.id] = data
        }
        guard queries == pendingQueries, !Task.isCancelled else {
            return biN("Bản nháp đã thay đổi hoặc Apply đã bị huỷ.", "The draft changed or Apply was cancelled.")
        }

        // Thực hiện Cascade Rename cho các bảng đã đổi tên trước khi thay dữ liệu / đồng bộ metadata.
        var tableRenameEdits: [ModelEdit] = []
        for pair in renames {
            if let cascadeRenameTable {
                if let reason = cascadeRenameTable(pair.old, pair.new) { return reason }
            } else {
                tableRenameEdits.append(.updateTable(name: pair.old, patch: TablePatch(name: pair.new)))
            }
        }

        var metadataSyncEdits: [ModelEdit] = []
        if queryMetadataDirty || !renames.isEmpty || !deletedLoadedTables.isEmpty || !deletedSavedQueries.isEmpty || !loadedTables.isEmpty || !queryEdits.isEmpty {
            if let sync = buildQueryMetadataSync(using: pendingQueries, updates: updates) {
                metadataSyncEdits.append(.syncQueryMetadata(sync))
            }
        }

        let unchained = Self.unchainRenames(queryEdits)
        let edits = drops + unchained.drops + tableRenameEdits + TableLoader.edits(for: loadedTables) + unchained.edits + metadataSyncEdits
        if !edits.isEmpty, let reason = editor.apply(edits) { return reason }
        markApplied(updates, results: results)
        return nil
    }

    /// Đổi tên tại chỗ (`setQuery(previousName:)`) chỉ an toàn khi không lệnh nào khác trong lần Apply dùng tên cũ hoặc tên mới của
    /// nó: đổi chéo, đổi nối, tạo mới lấy lại tên vừa đổi đi đều va tên còn đang có (review 024). Có va chạm thì mọi lệnh đổi tên quay
    /// về xoá dòng cũ rồi ghi dòng mới như trước specs/024 (mất `lineageTag` cũ).
    static func unchainRenames(_ edits: [ModelEdit]) -> (drops: [ModelEdit], edits: [ModelEdit]) {
        var released: [String: Int] = [:]
        var claimed: [String: Int] = [:]
        for (index, edit) in edits.enumerated() {
            guard case .setQuery(let name, _, _, let previous) = edit else { continue }
            claimed[name.lowercased()] = index
            if let previous { released[previous.lowercased()] = index }
        }
        let clash = edits.indices.contains { index in
            guard case .setQuery(let name, _, _, let previous?) = edits[index] else { return false }
            if let other = released[name.lowercased()], other != index { return true }
            if let other = claimed[previous.lowercased()], other != index { return true }
            return false
        }
        guard clash else { return ([], edits) }
        var drops: [ModelEdit] = []
        let rewritten = edits.map { edit -> ModelEdit in
            guard case .setQuery(let name, let expression, let description, let previous?) = edit else { return edit }
            drops.append(.dropQuery(name: previous))
            return .setQuery(name: name, expression: expression, description: description)
        }
        return (drops, rewritten)
    }

    private func buildQueryMetadataSync(using pendingQueries: [QueryModel],
                                        updates: [UUID: (tableName: String?, source: String, savedQueryName: String?)]) -> ModelEdit.QueryMetadataSync? {
        guard queryMetadataDirty || !queryGroups.isEmpty
                || pendingQueries.contains(where: { !$0.queryDescription.isEmpty || !$0.includeInRefresh })
                || parameters.contains(where: { !$0.description.isEmpty }) else {
            return nil
        }
        let folderByGroupID = groupFolderPaths()
        let groupDefs: [ModelMetadata.QueryGroupDefinition] = queryGroups.enumerated().compactMap { offset, group in
            guard let folder = folderByGroupID[group.id] else { return nil }
            return ModelMetadata.QueryGroupDefinition(
                folder: folder,
                description: group.description.isEmpty ? nil : group.description,
                order: offset
            )
        }
        var qgFolders: [String: String] = [:]
        var tableDescs: [String: String] = [:]
        var exprDescs: [String: String] = [:]
        var excluded: Set<String> = []
        var order: [String] = []
        for query in pendingQueries {
            let effectiveName = updates[query.id]?.tableName ?? query.loadedTableName ?? query.name
            let finalName = query.enableLoad ? effectiveName : query.name
            order.append(finalName)
            if let gid = query.groupID, let folder = folderByGroupID[gid] {
                qgFolders[finalName] = folder
            }
            if query.enableLoad {
                tableDescs[finalName] = query.queryDescription
                if !query.includeInRefresh { excluded.insert(finalName) }
            } else {
                exprDescs[finalName] = query.queryDescription
            }
        }
        // Ghi mô tả tham số và giữ tên tham số trong PBI_QueryOrder.
        for param in parameters {
            if !param.description.isEmpty || (parameterEntries[param.id]?.originalDescription != param.description) {
                exprDescs[param.name] = param.description
            }
            if !order.contains(param.name) {
                order.append(param.name)
            }
        }
        return ModelEdit.QueryMetadataSync(
            groups: groupDefs,
            queryGroupFolders: qgFolders,
            tableDescriptions: tableDescs,
            expressionDescriptions: exprDescs,
            excludedFromRefresh: excluded,
            queryOrder: order
        )
    }

    private func applyError(_ error: Error, query: QueryModel) -> String {
        let detail = message(for: error, in: query)
        return biN("Truy vấn \"\(query.name)\" lỗi: \(detail)", "Query \"\(query.name)\" has an error: \(detail)")
    }
}
