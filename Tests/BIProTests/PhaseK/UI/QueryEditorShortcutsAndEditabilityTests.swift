import Foundation
import MEngine
import Testing
@testable import BIPro

@Suite("PhaseK — K1R-B03 & K1R-B04: Phím tắt và stepEditability")
struct QueryEditorShortcutsAndEditabilityTests {
    // MARK: K1R-B03 & K2-B05 Key Routing

    @Test("⌘Z và ⇧⌘Z định tuyến tới hoàn tác/làm lại khi không ở ô nhập")
    func undoRedoRoutesOutsideTextInput() {
        #expect(QueryEditorKeyRouting.route(
            key: .character("z"), modifiers: .command,
            isTextInputFocused: false, hasModalOverlay: false,
            canUndo: true, canRedo: false, hasSelectedColumns: true,
            isGridFocused: false,
            canDeleteColumns: false
        ) == .undo)

        #expect(QueryEditorKeyRouting.route(
            key: .character("Z"), modifiers: [.command, .shift],
            isTextInputFocused: false, hasModalOverlay: false,
            canUndo: false, canRedo: true, hasSelectedColumns: true,
            isGridFocused: false,
            canDeleteColumns: false
        ) == .redo)

        // Không còn gì để hoàn tác: vẫn nuốt phím trong editor để không rò ra cửa sổ báo cáo
        #expect(QueryEditorKeyRouting.route(
            key: .character("z"), modifiers: .command,
            isTextInputFocused: false, hasModalOverlay: false,
            canUndo: false, canRedo: false, hasSelectedColumns: true,
            isGridFocused: false,
            canDeleteColumns: false
        ) == .consumeNoOp)
    }

    @Test("⌘Z, ⇧⌘Z, Delete, ⌘C không cướp phím của ô nhập; hộp mở nuốt ⌘Z/⇧⌘Z và không chạy lệnh lưới")
    func shortcutsDoNotHijackTextInputOrModals() {
        for (key, mods): (QueryEditorKey, QueryEditorKeyModifiers) in [
            (.character("z"), .command),
            (.character("z"), [.command, .shift]),
            (.character("c"), .command),
            (.delete, []),
            (.forwardDelete, []),
        ] {
            #expect(QueryEditorKeyRouting.route(
                key: key, modifiers: mods,
                isTextInputFocused: true, hasModalOverlay: false,
                canUndo: true, canRedo: true, hasSelectedColumns: true,
                isGridFocused: true,
                canDeleteColumns: true
            ) == .passThrough)

            #expect(QueryEditorKeyRouting.route(
                key: key, modifiers: mods,
                isTextInputFocused: true, hasModalOverlay: true,
                canUndo: true, canRedo: true, hasSelectedColumns: true,
                isGridFocused: true,
                canDeleteColumns: true
            ) == .passThrough)
        }

        // B-F2: khi có hộp mở và không ở ô nhập, ⌘Z / ⇧⌘Z bị nuốt (.consumeNoOp), không passThrough tới báo cáo phía sau
        #expect(QueryEditorKeyRouting.route(
            key: .character("z"), modifiers: .command,
            isTextInputFocused: false, hasModalOverlay: true,
            canUndo: true, canRedo: true, hasSelectedColumns: true,
            isGridFocused: true,
            canDeleteColumns: true
        ) == .consumeNoOp)

        #expect(QueryEditorKeyRouting.route(
            key: .character("z"), modifiers: [.command, .shift],
            isTextInputFocused: false, hasModalOverlay: true,
            canUndo: true, canRedo: true, hasSelectedColumns: true,
            isGridFocused: true,
            canDeleteColumns: true
        ) == .consumeNoOp)

        // Khi có hộp mở, Delete và ⌘C không tác động lên lưới phía dưới
        for (key, mods): (QueryEditorKey, QueryEditorKeyModifiers) in [
            (.character("c"), .command),
            (.delete, []),
            (.forwardDelete, []),
        ] {
            #expect(QueryEditorKeyRouting.route(
                key: key, modifiers: mods,
                isTextInputFocused: false, hasModalOverlay: true,
                canUndo: true, canRedo: true, hasSelectedColumns: true,
                isGridFocused: true,
                canDeleteColumns: true
            ) == .passThrough)
        }
    }

    @Test("B-F1: Delete và ⌘C chỉ tác dụng khi lưới hoặc tiêu đề cột là chỗ bấm gần nhất")
    func deleteAndCopyRequireGridFocus() {
        var focus = QueryEditorFocusModel()
        // Ban đầu (chưa bấm lưới, dù cột đầu tự được chọn) -> Delete và ⌘C không tác dụng
        #expect(!focus.isGridFocused)
        #expect(QueryEditorKeyRouting.route(
            key: .delete, modifiers: [],
            isTextInputFocused: false, hasModalOverlay: false,
            canUndo: false, canRedo: false, hasSelectedColumns: true,
            isGridFocused: focus.isGridFocused,
            canDeleteColumns: focus.isGridFocused
        ) == .passThrough)
        #expect(QueryEditorKeyRouting.route(
            key: .character("c"), modifiers: .command,
            isTextInputFocused: false, hasModalOverlay: false,
            canUndo: false, canRedo: false, hasSelectedColumns: true,
            isGridFocused: focus.isGridFocused,
            canDeleteColumns: focus.isGridFocused
        ) == .passThrough)

        // Bấm lưới / tiêu đề cột -> Delete và ⌘C hoạt động
        focus.focusGrid()
        #expect(focus.isGridFocused)
        #expect(QueryEditorKeyRouting.route(
            key: .delete, modifiers: [],
            isTextInputFocused: false, hasModalOverlay: false,
            canUndo: false, canRedo: false, hasSelectedColumns: true,
            isGridFocused: focus.isGridFocused,
            canDeleteColumns: focus.isGridFocused
        ) == .deleteSelectedColumns)
        #expect(QueryEditorKeyRouting.route(
            key: .forwardDelete, modifiers: [],
            isTextInputFocused: false, hasModalOverlay: false,
            canUndo: false, canRedo: false, hasSelectedColumns: true,
            isGridFocused: focus.isGridFocused,
            canDeleteColumns: focus.isGridFocused
        ) == .deleteSelectedColumns)
        #expect(QueryEditorKeyRouting.route(
            key: .character("c"), modifiers: .command,
            isTextInputFocused: false, hasModalOverlay: false,
            canUndo: false, canRedo: false, hasSelectedColumns: true,
            isGridFocused: focus.isGridFocused,
            canDeleteColumns: focus.isGridFocused
        ) == .copySelectedColumns)

        // Không có cột chọn -> kể cả đang ở lưới cũng passThrough
        #expect(QueryEditorKeyRouting.route(
            key: .delete, modifiers: [],
            isTextInputFocused: false, hasModalOverlay: false,
            canUndo: false, canRedo: false, hasSelectedColumns: false,
            isGridFocused: focus.isGridFocused,
            canDeleteColumns: focus.isGridFocused
        ) == .passThrough)

        // Bấm một bước trong Applied Steps -> bỏ tiêu điểm lưới, Delete và ⌘C ngừng tác dụng lên cột
        focus.focusStepsPane()
        #expect(!focus.isGridFocused)
        #expect(QueryEditorKeyRouting.route(
            key: .delete, modifiers: [],
            isTextInputFocused: false, hasModalOverlay: false,
            canUndo: false, canRedo: false, hasSelectedColumns: true,
            isGridFocused: focus.isGridFocused,
            canDeleteColumns: focus.isGridFocused
        ) == .passThrough)
        #expect(QueryEditorKeyRouting.route(
            key: .character("c"), modifiers: .command,
            isTextInputFocused: false, hasModalOverlay: false,
            canUndo: false, canRedo: false, hasSelectedColumns: true,
            isGridFocused: focus.isGridFocused,
            canDeleteColumns: focus.isGridFocused
        ) == .passThrough)

        // Quay lại lưới rồi bấm khung Queries -> cũng bỏ tiêu điểm lưới
        focus.focusGrid()
        #expect(focus.isGridFocused)
        focus.focusQueriesPane()
        #expect(!focus.isGridFocused)
        #expect(QueryEditorKeyRouting.route(
            key: .delete, modifiers: [],
            isTextInputFocused: false, hasModalOverlay: false,
            canUndo: false, canRedo: false, hasSelectedColumns: true,
            isGridFocused: focus.isGridFocused,
            canDeleteColumns: focus.isGridFocused
        ) == .passThrough)
    }

    // MARK: K1R-B04 stepEditability

    @Test("Không còn tệp nào trong Sources/BIPro/Query/Editor/ đọc lockedStepCount")
    func editorDoesNotReadLockedStepCountDirectly() throws {
        let editorDir = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Sources/BIPro/Query/Editor", isDirectory: true)
        let enumerator = try #require(FileManager.default.enumerator(at: editorDir, includingPropertiesForKeys: nil))
        var offenders: [String] = []
        for case let url as URL in enumerator where url.pathExtension == "swift" {
            let content = try String(contentsOf: url, encoding: .utf8)
            if content.contains("lockedStepCount") {
                offenders.append(url.lastPathComponent)
            }
        }
        #expect(offenders.isEmpty, "Các tệp Editor/ vẫn đọc lockedStepCount: \(offenders.joined(separator: ", "))")
    }

    @Test("StepEditabilityDisplay trả đúng lý do khoá cho tooltip Applied Steps và Formula Bar")
    @MainActor
    func stepEditabilityDisplaySurfacesLockReason() {
        let state = QueryEditorState()
        state.addQuery(QueryModel(name: "Q", steps: [
            QueryStep(name: "Source", expression: #"AnalysisServices.Database("server", "cube")"#),
            QueryStep(name: "Next", expression: "Source"),
        ], lockedStepCount: 1), base: nil)

        let locked = state.stepEditability(at: 0)
        #expect(StepEditabilityDisplay.isLocked(locked))
        let reason = StepEditabilityDisplay.lockReason(locked) ?? ""
        #expect(!reason.isEmpty)
        #expect(reason.contains("AnalysisServices.Database"))

        let editable = state.stepEditability(at: 1)
        #expect(!StepEditabilityDisplay.isLocked(editable))
        #expect(StepEditabilityDisplay.lockReason(editable) == nil)
    }

    @Test("B-F9: Bước Drill Down ô có kind == navigation hiện nhãn Navigation, giữ nguyên tên binding M")
    @MainActor
    func cellDrillDownDisplaysNavigationLabelAndKeepsBindingName() async throws {
        let state = QueryEditorState()
        state.addQuery(QueryModel(name: "Q", steps: [
            QueryStep(name: "Source", expression: #"#table({"ID", "Day"}, {{1, #date(2025, 1, 1)}, {2, #date(2025, 1, 2)}})"#),
        ]), base: nil)
        await state.refresh()

        // Drill Down ô (row = 1) -> kind == "navigation", nhãn hiển thị "Navigation", binding vẫn là "Day"
        #expect(state.perform(.drillDown(column: "Day", row: 1)) == .applied)
        let navStep = try #require(state.selectedQuery?.steps.last)
        #expect(navStep.name == "Day")
        #expect(navStep.kind == "navigation")
        #expect(AppliedStepsDisplay.stepTitle(for: navStep) == "Navigation")

        // Drill Down cả cột (row = nil) -> hiện tên cột "Day"
        state.undo()
        #expect(state.perform(.drillDown(column: "Day", row: nil)) == .applied)
        let colStep = try #require(state.selectedQuery?.steps.last)
        #expect(colStep.name == "Day")
        #expect(colStep.kind != "navigation")
        #expect(AppliedStepsDisplay.stepTitle(for: colStep) == "Day")

        // Add as New Query từ ô -> bước điều hướng hiện "Navigation", binding tránh trùng tên truy vấn
        state.undo()
        #expect(state.addQueryFromDrillDown(column: "Day", row: 0) == nil)
        let newQueryNavStep = try #require(state.selectedQuery?.steps.last)
        #expect(newQueryNavStep.name == "Day1")
        #expect(newQueryNavStep.kind == "navigation")
        #expect(AppliedStepsDisplay.stepTitle(for: newQueryNavStep) == "Navigation")
    }

    @Test("B-F2: Khi có hộp mở và không ở ô nhập thì ⌘Z và ⇧⌘Z bị nuốt thay vì passThrough")
    func modalOverlayConsumesUndoRedoOutsideTextInput() {
        #expect(QueryEditorKeyRouting.route(
            key: .character("z"), modifiers: .command,
            isTextInputFocused: false, hasModalOverlay: true,
            canUndo: true, canRedo: true, hasSelectedColumns: true,
            isGridFocused: true,
            canDeleteColumns: true
        ) == .consumeNoOp)

        #expect(QueryEditorKeyRouting.route(
            key: .character("z"), modifiers: [.command, .shift],
            isTextInputFocused: false, hasModalOverlay: true,
            canUndo: true, canRedo: true, hasSelectedColumns: true,
            isGridFocused: true,
            canDeleteColumns: true
        ) == .consumeNoOp)

        // Khi đang gõ trong ô nhập bên trong hộp thoại thì vẫn passThrough cho ô nhập tự hoàn tác
        #expect(QueryEditorKeyRouting.route(
            key: .character("z"), modifiers: .command,
            isTextInputFocused: true, hasModalOverlay: true,
            canUndo: true, canRedo: true, hasSelectedColumns: true,
            isGridFocused: true,
            canDeleteColumns: true
        ) == .passThrough)
    }
}
