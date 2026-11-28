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
    /// Stub Đợt 1. Dùng cùng giới hạn và lý do với các thao tác sửa bước hiện có.
    public func stepEditability(at index: Int) -> StepEditability {
        guard let query = selectedQuery, query.steps.indices.contains(index) else {
            return .locked(reason: biN("Không có bước này.", "There is no such step."))
        }
        if let reason = lockedReason(query, index) {
            return .locked(reason: reason)
        }
        return .editable
    }

    /// Stub Đợt 1. Trả lý do khi không tạo được truy vấn, nil khi thành công.
    @discardableResult
    public func addQueryFromDrillDown(column: String, row: Int?) -> String? {
        biN("Lệnh này chưa cài.", "This command is not implemented yet.")
    }

    /// Stub Đợt 1. Trả nil khi chưa có danh sách giá trị.
    public func distinctValues(column: String, limit: Int) async -> DistinctValues? {
        nil
    }
}
