// Wave 3C (T019): One-Click Refresh — chạy lại truy vấn M của mọi bảng có nguồn bên ngoài,
// giữ nguyên quan hệ, measure, định dạng, visual; bảng lỗi giữ nguyên dữ liệu cũ.
import ColumnStore
import Foundation
import MEngine
import Observation
import PBIXKit

/// Phạm vi làm mới dữ liệu/lược đồ (`Refresh ▾` — Phase L4-04).
public enum RefreshScope: String, Sendable, Equatable {
    /// Cập nhật cả lược đồ cột lẫn toàn bộ dữ liệu hàng (mặc định).
    case schemaAndData
    /// Chỉ cập nhật lược đồ cột từ truy vấn nguồn M, giữ nguyên dữ liệu hiện có cho các cột không đổi.
    case schemaOnly
    /// Chỉ nạp lại dữ liệu hàng từ nguồn M, giữ nguyên cấu trúc lược đồ cột hiện tại của mô hình.
    case dataOnly
}

enum TableRefreshStatus: Equatable, Sendable {
    case pending
    case running
    case succeeded(rowCount: Int, changed: Bool)
    case skipped(reason: String)
    case failed(reason: String)
}

struct TableRefreshItem: Identifiable, Equatable, Sendable {
    let id: String
    let tableName: String
    var status: TableRefreshStatus
}

struct RefreshSummary: Equatable, Sendable {
    var succeeded: Int = 0
    var skipped: Int = 0
    var failed: Int = 0
    var changedTables: [String] = []
    var applyError: String? = nil
    var items: [TableRefreshItem] = []
}

@MainActor
@Observable
final class RefreshProgressState {
    var items: [TableRefreshItem] = []
    var isRunning: Bool = false
    var isCancelled: Bool = false
    var applyError: String? = nil

    var completedCount: Int {
        items.filter {
            switch $0.status {
            case .pending, .running: false
            case .succeeded, .skipped, .failed: true
            }
        }.count
    }

    var progressFraction: Double {
        guard !items.isEmpty else { return 1 }
        return Double(completedCount) / Double(items.count)
    }

    func updateStatus(table: String, _ status: TableRefreshStatus) {
        if let idx = items.firstIndex(where: { $0.tableName == table }) {
            items[idx].status = status
        }
    }
}

enum RefreshCoordinator {
    /// Kiểm tra xem biểu thức M có phải bảng Enter Data nội tuyến (`Table.FromRows(Json.Document(Binary.Decompress(...)))`) không.
    static func isEnterDataExpression(_ source: String) -> Bool {
        source.contains("Table.FromRows(Json.Document(Binary.Decompress(")
    }

    /// Đánh giá lại tất cả bảng M-backed của mô hình theo `scope` (`schemaAndData`, `schemaOnly`, `dataOnly`).
    @MainActor
    static func evaluateAll(
        metadata: ModelMetadata,
        scope: RefreshScope = .schemaAndData,
        existingTable: @escaping @Sendable (String) -> TableData?,
        progress: RefreshProgressState? = nil
    ) async -> (refreshed: [LoadedTable], summary: RefreshSummary) {
        let userTables = metadata.userTables
        let initialItems = userTables.map { TableRefreshItem(id: $0.name, tableName: $0.name, status: .pending) }
        progress?.items = initialItems
        progress?.isRunning = true
        progress?.isCancelled = false
        progress?.applyError = nil

        var items = initialItems
        var refreshed: [LoadedTable] = []
        var summary = RefreshSummary()

        // Chuẩn bị trước các truy vấn không nạp (shared expressions) để bảng có thể tham chiếu chéo.
        var sharedBindings = SourceFunctions.bindings
        if !metadata.expressionBodies.isEmpty {
            let sharedEnv = MEnvironment(bindings: sharedBindings)
            let sharedEval = MEvaluator(environment: sharedEnv)
            for (exprName, exprSource) in metadata.expressionBodies.sorted(by: { $0.key < $1.key }) {
                if let val = try? await sharedEval.evaluate(source: exprSource) {
                    sharedBindings[exprName] = val
                }
            }
        }

        for idx in userTables.indices {
            if progress?.isCancelled == true {
                let reason = bi("Đã huỷ bởi người dùng", "Cancelled by user")
                items[idx].status = .skipped(reason: reason)
                progress?.updateStatus(table: items[idx].tableName, .skipped(reason: reason))
                summary.skipped += 1
                continue
            }
            let table = userTables[idx]
            let tableName = table.name

            // 1. Bỏ qua bảng tính toán DAX (ModelRuntime sẽ tự tính lại sau khi áp dụng bảng mới).
            if metadata.calculatedTableExpressions[tableName] != nil {
                let reason = bi("Bảng tính toán DAX (tự tính lại)", "DAX calculated table (auto-recomputed)")
                items[idx].status = .skipped(reason: reason)
                progress?.updateStatus(table: tableName, .skipped(reason: reason))
                summary.skipped += 1
                continue
            }

            // 2. Bỏ qua bảng không có truy vấn M.
            guard let mSource = metadata.partitionQueries[tableName]?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !mSource.isEmpty else {
                let reason = bi("Không có truy vấn nguồn M", "No Power Query M source")
                items[idx].status = .skipped(reason: reason)
                progress?.updateStatus(table: tableName, .skipped(reason: reason))
                summary.skipped += 1
                continue
            }

            // 3. Bỏ qua bảng Enter Data nội tuyến.
            if isEnterDataExpression(mSource) {
                let reason = bi("Bảng nhập thủ công (Enter Data)", "Manual Enter Data table")
                items[idx].status = .skipped(reason: reason)
                progress?.updateStatus(table: tableName, .skipped(reason: reason))
                summary.skipped += 1
                continue
            }

            items[idx].status = .running
            progress?.updateStatus(table: tableName, .running)

            let bindingsSnapshot = sharedBindings
            let result: Result<TableData, Error> = await Task.detached(priority: .userInitiated) {
                do {
                    let env = MEnvironment(bindings: bindingsSnapshot)
                    let value = try await MEvaluator(environment: env).evaluate(source: mSource)
                    guard case .table(let fresh) = value else {
                        throw MError.expression(biN("Truy vấn trả về \(value.kindName), không phải bảng", "The query returned \(value.kindName), not a table"))
                    }
                    return .success(fresh)
                } catch {
                    return .failure(error)
                }
            }.value

            switch result {
            case .success(let fresh):
                let currentData = await Task.detached(priority: .userInitiated) { existingTable(tableName) }.value
                let applied = applyScope(scope, fresh: fresh, current: currentData)
                let changed = applied.changed
                let finalTable = applied.table
                if changed {
                    refreshed.append(LoadedTable(name: tableName, queryName: tableName, data: finalTable, status: .replaced, queryText: mSource))
                    summary.changedTables.append(tableName)
                }
                sharedBindings[tableName] = .table(finalTable)
                items[idx].status = .succeeded(rowCount: finalTable.rowCount, changed: changed)
                progress?.updateStatus(table: tableName, .succeeded(rowCount: finalTable.rowCount, changed: changed))
                summary.succeeded += 1

            case .failure(let error):
                let detail = (error as? MError)?.message ?? String(describing: error)
                items[idx].status = .failed(reason: detail)
                progress?.updateStatus(table: tableName, .failed(reason: detail))
                summary.failed += 1
            }
        }

        summary.items = items
        progress?.isRunning = false
        return (refreshed, summary)
    }

    /// Áp dụng phạm vi `RefreshScope` giữa bảng mới nạp (`fresh`) và bảng hiện có (`current`).
    static func applyScope(_ scope: RefreshScope, fresh: TableData, current: TableData?) -> (table: TableData, changed: Bool) {
        guard let current else {
            return (fresh, true)
        }
        switch scope {
        case .schemaAndData:
            let changed = !MTables.identical(current, fresh)
            return (fresh, changed)

        case .schemaOnly:
            let curSig = current.columns.map { ($0.name.lowercased(), $0.data.type) }
            let freshSig = fresh.columns.map { ($0.name.lowercased(), $0.data.type) }
            let schemaChanged = curSig.count != freshSig.count || zip(curSig, freshSig).contains { $0.0 != $1.0 || $0.1 != $1.1 }
            guard schemaChanged else { return (current, false) }
            let curByName = Dictionary(current.columns.map { ($0.name.lowercased(), $0) }, uniquingKeysWith: { first, _ in first })
            let rowCount = current.rowCount
            let rebuiltCols: [TableColumn] = fresh.columns.map { freshCol in
                if let existing = curByName[freshCol.name.lowercased()], existing.data.type == freshCol.data.type {
                    return TableColumn(name: freshCol.name, data: existing.data, sourceType: freshCol.sourceType)
                }
                return TableColumn(name: freshCol.name, data: emptyColumnData(type: freshCol.data.type, count: rowCount), sourceType: freshCol.sourceType)
            }
            let rebuilt = (try? TableData(columns: rebuiltCols)) ?? fresh
            return (rebuilt, true)

        case .dataOnly:
            let freshByName = Dictionary(fresh.columns.map { ($0.name.lowercased(), $0) }, uniquingKeysWith: { first, _ in first })
            let rowCount = fresh.rowCount
            let projectedCols: [TableColumn] = current.columns.map { curCol in
                if let incoming = freshByName[curCol.name.lowercased()], incoming.data.type == curCol.data.type {
                    return TableColumn(name: curCol.name, data: incoming.data, sourceType: curCol.sourceType)
                }
                return TableColumn(name: curCol.name, data: emptyColumnData(type: curCol.data.type, count: rowCount), sourceType: curCol.sourceType)
            }
            let projected = (try? TableData(columns: projectedCols)) ?? current
            let changed = !MTables.identical(current, projected)
            return (projected, changed)
        }
    }

    private static func emptyColumnData(type: DAXType, count: Int) -> ColumnData {
        switch type {
        case .integer: ColumnBuilder.integers(Array(repeating: nil, count: count))
        case .double: ColumnBuilder.doubles(Array(repeating: nil, count: count))
        case .currency: ColumnBuilder.currency(Array(repeating: nil, count: count))
        case .dateTime: ColumnBuilder.dateTimes(Array(repeating: nil, count: count))
        case .boolean: ColumnBuilder.booleans(Array(repeating: nil, count: count))
        case .string: ColumnBuilder.strings(Array(repeating: nil, count: count))
        }
    }
}
