import Foundation

/// Logic chọn cột trong lưới xem trước Power Query (K1R-B02, K2-B05).
/// Tách khỏi View để test độc lập.
public struct ColumnSelectionModel: Equatable, Sendable {
    public private(set) var selectedColumns: [String]
    public private(set) var anchorColumn: String?

    public init(selectedColumns: [String] = [], anchorColumn: String? = nil) {
        self.selectedColumns = selectedColumns
        self.anchorColumn = anchorColumn ?? selectedColumns.last
    }

    /// Đồng bộ lựa chọn khi đổi truy vấn, đổi bước hoặc đổi tên cột:
    /// bỏ mọi cột không còn trong `availableColumns`; nếu không còn cột nào thì chọn cột đầu.
    public mutating func reconcile(availableColumns: [String]) {
        let availableSet = Set(availableColumns)
        var seen = Set<String>()
        selectedColumns = selectedColumns.filter { availableSet.contains($0) && seen.insert($0).inserted }
        if let anchor = anchorColumn, !availableSet.contains(anchor) {
            anchorColumn = selectedColumns.last
        }
        if selectedColumns.isEmpty, let first = availableColumns.first {
            selectedColumns = [first]
            anchorColumn = first
        } else if availableColumns.isEmpty {
            selectedColumns = []
            anchorColumn = nil
        }
    }

    /// Bấm thường một cột: chọn duy nhất cột đó và đặt làm điểm neo.
    public mutating func selectSingle(_ column: String, availableColumns: [String]) {
        guard availableColumns.contains(column) else {
            reconcile(availableColumns: availableColumns)
            return
        }
        selectedColumns = [column]
        anchorColumn = column
    }

    /// ⌘+bấm: bật hoặc tắt chọn cột đó; giữ nguyên các cột không liền kề khác.
    public mutating func toggle(_ column: String, availableColumns: [String]) {
        guard availableColumns.contains(column) else {
            reconcile(availableColumns: availableColumns)
            return
        }
        if let idx = selectedColumns.firstIndex(of: column) {
            selectedColumns.remove(at: idx)
            if anchorColumn == column {
                anchorColumn = selectedColumns.last
            }
        } else {
            selectedColumns.append(column)
            anchorColumn = column
        }
    }

    /// ⇧+bấm: chọn khoảng liền kề từ điểm neo tới `column` theo thứ tự cột trong bảng.
    public mutating func selectRange(to column: String, availableColumns: [String]) {
        guard let targetIdx = availableColumns.firstIndex(of: column) else {
            reconcile(availableColumns: availableColumns)
            return
        }
        let anchorIdx = anchorColumn.flatMap { availableColumns.firstIndex(of: $0) }
            ?? selectedColumns.last.flatMap { availableColumns.firstIndex(of: $0) }
            ?? targetIdx
        if anchorColumn == nil || !availableColumns.contains(anchorColumn!) {
            anchorColumn = availableColumns[anchorIdx]
        }
        let lower = min(anchorIdx, targetIdx)
        let upper = max(anchorIdx, targetIdx)
        selectedColumns = Array(availableColumns[lower...upper])
    }

    /// Chuột phải tiêu đề cột: giữ vùng chọn nhiều cột nếu cột đó đang được chọn; ngược lại chọn riêng nó.
    public mutating func prepareForContextMenu(on column: String, availableColumns: [String]) {
        if !selectedColumns.contains(column) {
            selectSingle(column, availableColumns: availableColumns)
        }
    }

    /// Trả các cột đang chọn theo đúng thứ tự cột trong bảng.
    public func orderedSelected(in availableColumns: [String]) -> [String] {
        let selectedSet = Set(selectedColumns)
        return availableColumns.filter { selectedSet.contains($0) }
    }
}
