// Phase F (T060): nối Query Editor vào tài liệu. Mở từ Ribbon "Biến đổi dữ liệu" (liệt kê truy vấn đã có trong file, bước đọc từ file
// bị khoá) hoặc từ Navigator "Chuyển đổi dữ liệu" (truy vấn mới từ bảng đang chọn). "Close & Apply" đi qua `closeAndApply`
// (một bước ⌘Z, tất cả hoặc không); bị từ chối thì cửa sổ ở lại và hiện lý do ở thanh dưới.

import ColumnStore
import Foundation
import PBIXKit

extension DocumentState {
    /// Lý do nút "Biến đổi dữ liệu" chưa dùng được, nil khi dùng được.
    var queryEditorBlocker: String? {
        if getDataBlocker != nil { return biN("File không có mô hình dữ liệu để biến đổi", "The file has no data model to transform") }
        if deferredQueryEditorState?.isApplying == true { return biN("Đang áp dụng truy vấn", "Applying queries") }
        return queryEditorState == nil ? nil : biN("Query Editor đang mở", "Query Editor is open")
    }

    /// Mở Query Editor với truy vấn đã có và chọn truy vấn mới nhất từ Get Data.
    func showQueryEditor(loaded: [LoadedTable] = []) {
        guard queryEditorBlocker == nil else { return }
        let editor = deferredQueryEditorState ?? QueryEditorState()
        if deferredQueryEditorState == nil, let metadata = workspace.metadata {
            // Dựng bảng nền lười để mở Query Editor nhanh ngay cả khi có bảng lớn.
            editor.addQueries(from: metadata) { [workspace] name in
                let dateColumns = Set(metadata.columns.lazy.filter {
                    $0.tableName == name && ($0.formatString == "Long Date" || $0.formatString == "Short Date")
                }.map(\.name))
                return (try? workspace.table(name)).flatMap { TableDataEncoding.tableData(from: $0, dateColumns: dateColumns) }
            }
        }
        let firstNewQuery = editor.queries.count
        for table in loaded { editor.addQuery(from: table) }
        if editor.queries.indices.contains(firstNewQuery) { editor.selectQuery(editor.queries[firstNewQuery].id) }
        deferredQueryEditorState = nil
        queryEditorState = editor
    }

    /// Đóng editor, giữ bản nháp để mở lại hoặc ra quyết định ngoài editor.
    func closeQueryEditor() {
        guard let editor = queryEditorState, !editor.isApplying else { return }
        if editor.hasPendingChanges || editor.hasUnappliedQueries {
            deferredQueryEditorState = editor
        }
        queryEditorState = nil
    }

    func discardDeferredQueryChanges() {
        guard deferredQueryEditorState?.isApplying != true else { return }
        deferredQueryEditorState = nil
    }

    /// Áp dụng mọi truy vấn vào mô hình. Chỉ đóng khi người dùng chọn áp dụng và đóng.
    func applyQueryEditor(closeAfterApplying: Bool = true) {
        guard let editor = queryEditorState ?? deferredQueryEditorState, !editor.isApplying else { return }
        editor.isApplying = true
        editor.applyMessage = nil
        Task { @MainActor in
            let reason = await editor.closeAndApply(to: modelEditor, existingTableNames: existingTableNames)
            editor.isApplying = false
            if let reason {
                editor.applyMessage = reason
                if deferredQueryEditorState === editor {
                    deferredQueryEditorState = nil
                    queryEditorState = editor
                }
            } else {
                if table == nil { table = workspace.userTables.first?.name }
                if deferredQueryEditorState === editor { deferredQueryEditorState = nil }
                if closeAfterApplying { queryEditorState = nil }
            }
        }
    }
}
