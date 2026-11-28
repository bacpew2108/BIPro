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
            canUndo: true, canRedo: false, hasSelectedColumns: true
        ) == .undo)

        #expect(QueryEditorKeyRouting.route(
            key: .character("Z"), modifiers: [.command, .shift],
            isTextInputFocused: false, hasModalOverlay: false,
            canUndo: false, canRedo: true, hasSelectedColumns: true
        ) == .redo)

        // Không còn gì để hoàn tác: vẫn nuốt phím trong editor để không rò ra cửa sổ báo cáo
        #expect(QueryEditorKeyRouting.route(
            key: .character("z"), modifiers: .command,
            isTextInputFocused: false, hasModalOverlay: false,
            canUndo: false, canRedo: false, hasSelectedColumns: true
        ) == .consumeNoOp)
    }

    @Test("⌘Z, ⇧⌘Z, Delete, ⌘C không cướp phím của ô nhập hay hộp thoại")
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
                canUndo: true, canRedo: true, hasSelectedColumns: true
            ) == .passThrough)

            #expect(QueryEditorKeyRouting.route(
                key: key, modifiers: mods,
                isTextInputFocused: false, hasModalOverlay: true,
                canUndo: true, canRedo: true, hasSelectedColumns: true
            ) == .passThrough)
        }
    }

    @Test("Delete xoá cột đang chọn và ⌘C chép cột đang chọn ngoài ô nhập")
    func deleteAndCopyRouteForSelectedColumns() {
        #expect(QueryEditorKeyRouting.route(
            key: .delete, modifiers: [],
            isTextInputFocused: false, hasModalOverlay: false,
            canUndo: false, canRedo: false, hasSelectedColumns: true
        ) == .deleteSelectedColumns)

        #expect(QueryEditorKeyRouting.route(
            key: .forwardDelete, modifiers: [],
            isTextInputFocused: false, hasModalOverlay: false,
            canUndo: false, canRedo: false, hasSelectedColumns: true
        ) == .deleteSelectedColumns)

        #expect(QueryEditorKeyRouting.route(
            key: .delete, modifiers: [],
            isTextInputFocused: false, hasModalOverlay: false,
            canUndo: false, canRedo: false, hasSelectedColumns: false
        ) == .passThrough)

        #expect(QueryEditorKeyRouting.route(
            key: .character("c"), modifiers: .command,
            isTextInputFocused: false, hasModalOverlay: false,
            canUndo: false, canRedo: false, hasSelectedColumns: true
        ) == .copySelectedColumns)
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
            QueryStep(name: "Source", expression: #"#table({"ID"}, {{1}})"#),
            QueryStep(name: "Next", expression: "Source"),
        ], lockedStepCount: 1), base: nil)

        let locked = state.stepEditability(at: 0)
        #expect(StepEditabilityDisplay.isLocked(locked))
        #expect(!(StepEditabilityDisplay.lockReason(locked) ?? "").isEmpty)

        let editable = state.stepEditability(at: 1)
        #expect(!StepEditabilityDisplay.isLocked(editable))
        #expect(StepEditabilityDisplay.lockReason(editable) == nil)
    }
}
