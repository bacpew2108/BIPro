// G-4 (docs/tasks/k1-review.md): Delete chỉ xoá đúng những cột người dùng vừa bấm tiêu đề. Bấm chỗ khác, cột đang chọn bị đổi
// tự động, hoặc nội dung đang xem đổi (xoá cột, hoàn tác, đổi bước) thì Delete không còn tác dụng lên cột. ⌘C vẫn chép cột
// đang chọn sau khi bấm trong lưới.
import MEngine
import Testing
@testable import BIPro

@MainActor
@Suite struct QueryEditorColumnFocusTests {
    /// Hai truy vấn, đang xem bước cuối (`Reversed Rows`) của `Q`.
    private func editor() async throws -> QueryEditorState {
        let state = QueryEditorState()
        state.addQuery(QueryModel(name: "Other", steps: [QueryStep(name: "Source", expression: #"#table({"Z"}, {{9}})"#)]), base: nil)
        state.addQuery(QueryModel(name: "Q", steps: [QueryStep(name: "Source", expression: #"#table({"A", "B", "C"}, {{1, 2, 3}})"#)]), base: nil)
        state.selectQuery(try #require(state.queries.first { $0.name == "Q" }).id)
        await state.refresh()
        try #require(state.perform(.reverseRows) == .applied)
        await state.refresh()
        try #require(state.preview?.columns.map(\.name) == ["A", "B", "C"])
        return state
    }

    private func route(_ key: QueryEditorKey, _ modifiers: QueryEditorKeyModifiers, _ focus: QueryEditorFocusModel,
                       _ selected: [String], _ state: QueryEditorState) -> QueryEditorKeyAction {
        QueryEditorKeyRouting.route(key: key, modifiers: modifiers, isTextInputFocused: false, hasModalOverlay: false,
                                    canUndo: state.canUndo, canRedo: state.canRedo, hasSelectedColumns: !selected.isEmpty,
                                    isGridFocused: focus.isGridFocused,
                                    canDeleteColumns: focus.canDeleteColumns(selected, in: state))
    }

    private func delete(_ focus: QueryEditorFocusModel, _ selected: [String], _ state: QueryEditorState) -> QueryEditorKeyAction {
        route(.delete, [], focus, selected, state)
    }

    private func clickedHeader(_ columns: [String], _ state: QueryEditorState) -> QueryEditorFocusModel {
        var focus = QueryEditorFocusModel()
        focus.focusColumns(columns, in: state)
        return focus
    }

    @Test func deleteWorksRightAfterClickingAColumnHeader() async throws {
        let state = try await editor()
        #expect(delete(QueryEditorFocusModel(), ["A"], state) == .passThrough)
        #expect(delete(clickedHeader(["B"], state), ["B"], state) == .deleteSelectedColumns)
    }

    @Test func deleteNeverRemovesAColumnSelectedAutomatically() async throws {
        let state = try await editor()
        let focus = clickedHeader(["B"], state)
        // Cột đã bấm biến mất (ví dụ làm mới nguồn) và lưới tự chọn cột đầu.
        #expect(delete(focus, ["A"], state) == .passThrough)
    }

    @Test func undoingAColumnDeletionDoesNotRearmDelete() async throws {
        let state = try await editor()
        let focus = clickedHeader(["B"], state)
        try #require(state.perform(.removeColumns(["B"])) == .applied)
        await state.refresh()
        #expect(delete(focus, ["A"], state) == .passThrough)
        state.undo()
        await state.refresh()
        // Lưới giữ cột tự chọn sau khi hoàn tác.
        #expect(delete(focus, ["A"], state) == .passThrough)
    }

    @Test func deletingAColumnDisarmsDeleteBeforeTheSelectionCatchesUp() async throws {
        let state = try await editor()
        let focus = clickedHeader(["B"], state)
        try #require(state.perform(.removeColumns(["B"])) == .applied)
        // Phím giữ lặp lại trước khi lưới cập nhật lựa chọn: không thêm bước xoá lần hai.
        #expect(delete(focus, ["B"], state) == .passThrough)
    }

    @Test func clickingElsewhereStopsDeleteFromRemovingColumns() async throws {
        let state = try await editor()
        var focus = clickedHeader(["B"], state)
        focus.focusOther()
        #expect(delete(focus, ["B"], state) == .passThrough)
        #expect(route(.character("c"), .command, focus, ["B"], state) == .passThrough)
    }

    @Test func clickingADataCellKeepsCopyButNotDelete() async throws {
        let state = try await editor()
        var focus = clickedHeader(["B"], state)
        focus.focusCells()
        #expect(delete(focus, ["B"], state) == .passThrough)
        #expect(route(.character("c"), .command, focus, ["B"], state) == .copySelectedColumns)
    }

    @Test(arguments: ["xoá bước", "chọn bước khác", "chọn truy vấn khác", "hoàn tác"])
    func changingWhatIsShownDisarmsDeleteButNotCopy(action: String) async throws {
        let state = try await editor()
        let focus = clickedHeader(["B"], state)
        switch action {
        case "xoá bước": #expect(state.deleteStep(at: 1) == nil)
        case "chọn bước khác": state.selectStep(0)
        case "chọn truy vấn khác": state.selectQuery(try #require(state.queries.first { $0.name == "Other" }).id)
        default: state.undo()
        }
        await state.refresh()
        #expect(delete(focus, ["B"], state) == .passThrough, "\(action)")
        #expect(route(.character("c"), .command, focus, ["B"], state) == .copySelectedColumns, "\(action)")
    }
}
