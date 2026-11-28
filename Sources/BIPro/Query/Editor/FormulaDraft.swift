import Foundation

/// Chữ đang có trong thanh công thức, gắn với bước nó được lấy ra (U-2): truy vấn, bước đang chọn hay biểu thức đã đổi thì chữ
/// đó không được ghi nữa.
struct FormulaDraft: Equatable {
    var text = ""
    private var origin: Origin?

    private struct Origin: Equatable {
        let queryID: UUID
        let stepIndex: Int
        let expression: String
    }

    static func display(_ expression: String) -> String {
        expression.hasPrefix("=") ? expression : "= " + expression
    }

    @MainActor mutating func sync(from state: QueryEditorState) {
        origin = Self.origin(of: state)
        text = origin.map { Self.display($0.expression) } ?? ""
    }

    /// Ghi chữ vào bước của nó. Trả về lỗi để hiện dưới thanh công thức, khi đó chữ đã gõ được giữ.
    @MainActor mutating func commit(to state: QueryEditorState) -> String? {
        guard let origin, origin == Self.origin(of: state) else {
            sync(from: state)
            return nil
        }
        // Ô chữ gọi `onCommit` cả khi không đổi gì; bước bị khoá không được vì thế mà báo lỗi.
        guard text != Self.display(origin.expression) else { return nil }
        var raw = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if raw.hasPrefix("=") {
            raw = String(raw.dropFirst()).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        if let error = state.setExpression(at: origin.stepIndex, raw) { return error }
        sync(from: state)
        return nil
    }

    @MainActor private static func origin(of state: QueryEditorState) -> Origin? {
        guard let query = state.selectedQuery, let index = state.selectedStepIndex, query.steps.indices.contains(index) else { return nil }
        return Origin(queryID: query.id, stepIndex: index, expression: query.steps[index].expression)
    }
}
