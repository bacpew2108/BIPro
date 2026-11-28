import ColumnStore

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
}
