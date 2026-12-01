// U-1, U-2 (docs/tasks/k1-review.md): thanh công thức không tự giữ bàn phím của Power Query Editor, và chữ trong đó
// chỉ ghi vào đúng bước nó được lấy ra.
import AppKit
import SwiftUI
import Testing
@testable import BIPro

/// Cửa sổ ngoài màn hình tự nhận là đang hoạt động, để AppKit và SwiftUI cấp tiêu điểm mà không chiếm bàn phím thật.
private final class OffscreenKeyWindow: NSWindow {
    override var isKeyWindow: Bool { true }
    override var isMainWindow: Bool { true }
    override var canBecomeKey: Bool { true }
}

@MainActor
@Suite(.serialized) struct QueryEditorTextFocusTests {
    private func editor() async throws -> QueryEditorState {
        let state = QueryEditorState()
        state.addQuery(QueryModel(name: "Q", steps: [
            QueryStep(name: "Source", expression: #"#table({"A", "B"}, {{1, 2}})"#),
            QueryStep(name: "Reversed Rows", expression: "Table.ReverseRows(Source)"),
        ]), base: nil)
        state.addQuery(QueryModel(name: "Other", steps: [QueryStep(name: "Source", expression: #"#table({"Z"}, {{9}})"#)]), base: nil)
        state.selectQuery(try #require(state.queries.first { $0.name == "Q" }).id)
        state.selectStep(1)
        await state.refresh()
        return state
    }

    private func settle() async {
        for _ in 0..<20 { try? await Task.sleep(for: .milliseconds(30)) }
    }

    private func open(_ view: some View) async -> NSWindow {
        _ = NSApplication.shared
        let window = OffscreenKeyWindow(contentRect: NSRect(x: -20_000, y: -20_000, width: 1400, height: 900),
                                        styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.alphaValue = 0   // AppKit có thể kéo cửa sổ về màn hình: giữ trong suốt để không nháy khi chạy test
        window.contentView = NSHostingView(rootView: view)
        window.orderFrontRegardless()
        window.setFrameOrigin(NSPoint(x: -20_000, y: -20_000))
        await settle()
        return window
    }

    private func close(_ window: NSWindow) {
        window.orderOut(nil)
        window.contentView = nil
    }

    private func openEditor(_ state: QueryEditorState, textFocus: QueryEditorTextFocus = QueryEditorTextFocus()) async -> NSWindow {
        await open(QueryEditorWindow(state: state, existingTableNames: [], onApply: { _ in }, onClose: {}, textFocus: textFocus))
    }

    /// Bước AppKit làm khi sheet hiện: đưa tiêu điểm vào ô nhập đầu tiên.
    private func appKitMovesFocusToNextField(_ window: NSWindow) async {
        window.selectNextKeyView(nil)
        await settle()
    }

    private func userClicks(_ window: NSWindow) async throws {
        let event = try #require(NSEvent.mouseEvent(
            with: .leftMouseDown, location: NSPoint(x: 2, y: 2), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
            windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1))
        NSApp.sendEvent(event)
        let up = try #require(NSEvent.mouseEvent(
            with: .leftMouseUp, location: NSPoint(x: 2, y: 2), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
            windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 0))
        NSApp.sendEvent(up)
        await settle()
    }

    private func expressions(_ state: QueryEditorState) -> [[String]] { state.queries.map { $0.steps.map(\.expression) } }

    @Test func focusGivenToATextFieldBeforeTheUserTouchesTheEditorIsReleased() async throws {
        let state = try await editor()
        let before = expressions(state)
        let window = await openEditor(state)
        defer { close(window) }
        await appKitMovesFocusToNextField(window)
        #expect(!(window.firstResponder is NSText), "ô nhập đang giữ bàn phím lúc mở editor")
        #expect(expressions(state) == before)
        #expect(!state.hasPendingChanges)
    }

    @Test func aTextFieldKeepsTheKeyboardOnceTheUserHasClicked() async throws {
        let state = try await editor()
        let window = await openEditor(state)
        defer { close(window) }
        try await userClicks(window)
        await appKitMovesFocusToNextField(window)
        #expect(window.firstResponder is NSText)
    }

    @Test func endingTextEditingReleasesTheKeyboard() async throws {
        let window = await open(TextField("", text: .constant("abc")).frame(width: 200))
        defer { close(window) }
        let focus = QueryEditorTextFocus()
        focus.window = window
        focus.userDidInteract()
        await appKitMovesFocusToNextField(window)
        try #require(window.firstResponder is NSText)
        focus.endEditing()
        #expect(!(window.firstResponder is NSText))
    }

    /// Bấm sang bước khác khi đang gõ: chữ được ghi vào bước đang sửa ngay trong `endEditing`, trước khi bước chọn đổi.
    @Test func endingTextEditingWritesTheTypedFormulaBeforeTheNextAction() async throws {
        let state = try await editor()
        let focus = QueryEditorTextFocus()
        let window = await openEditor(state, textFocus: focus)
        defer { close(window) }
        try await userClicks(window)
        await appKitMovesFocusToNextField(window)
        let field = try #require(window.firstResponder as? NSTextView)
        try #require(field.string == "= Table.ReverseRows(Source)")
        field.insertText("= Table.FirstN(Source, 1)", replacementRange: NSRange(location: 0, length: (field.string as NSString).length))
        await settle()
        focus.endEditing()
        #expect(!(window.firstResponder is NSText))
        #expect(state.selectedQuery?.steps[1].expression == "Table.FirstN(Source, 1)")
        state.selectStep(0)
        await settle()
        #expect(state.selectedQuery?.steps.map(\.expression) == [#"#table({"A", "B"}, {{1, 2}})"#, "Table.FirstN(Source, 1)"])
    }

    private func textField(showing text: String, in view: NSView) -> NSTextField? {
        if let field = view as? NSTextField, field.isEditable, field.stringValue == text { return field }
        return view.subviews.lazy.compactMap { textField(showing: text, in: $0) }.first
    }

    /// `onCommit` của ô chữ còn chạy thêm lần nữa sau khi nhả bàn phím, lúc truy vấn đang chọn có thể đã khác.
    @Test func aTypedQueryNameGoesOnlyToTheQueryItWasTypedFor() async throws {
        let state = try await editor()
        let focus = QueryEditorTextFocus()
        let window = await openEditor(state, textFocus: focus)
        defer { close(window) }
        try await userClicks(window)
        let content = try #require(window.contentView)
        let name = try #require(textField(showing: "Q", in: content))
        window.makeFirstResponder(name)
        let field = try #require(window.firstResponder as? NSTextView)
        field.insertText("Doanh thu", replacementRange: NSRange(location: 0, length: (field.string as NSString).length))
        await settle()
        focus.endEditing()
        #expect(state.queries.map(\.name) == ["Doanh thu", "Other"])
        state.selectQuery(try #require(state.queries.first { $0.name == "Other" }).id)
        await settle()
        #expect(state.queries.map(\.name) == ["Doanh thu", "Other"])
    }

    @Test func aClickInsideTheFocusedFieldKeepsItsKeyboard() async throws {
        let window = await open(TextField("", text: .constant("abc")).frame(width: 200))
        defer { close(window) }
        let focus = QueryEditorTextFocus()
        focus.window = window
        focus.userDidInteract()
        await appKitMovesFocusToNextField(window)
        let field = try #require(window.firstResponder as? NSTextView)
        focus.endEditing(clickedAt: field.convert(NSPoint(x: field.bounds.midX, y: field.bounds.midY), to: nil))
        #expect(window.firstResponder is NSText)
        focus.endEditing(clickedAt: NSPoint(x: 2, y: 2))
        #expect(!(window.firstResponder is NSText))
    }

    /// Ô chữ gọi `onCommit` cả khi không đổi gì: bước bị khoá không được báo lỗi.
    @Test func leavingAnUnchangedFormulaOnALockedStepReportsNothing() async throws {
        let state = QueryEditorState()
        state.addQuery(QueryModel(name: "Q", steps: [QueryStep(name: "Source", expression: #"AnalysisServices.Database("server", "cube")"#)],
                                  lockedStepCount: 1), base: nil)
        await state.refresh()
        try #require(state.stepEditability(at: 0) != .editable)
        var draft = FormulaDraft()
        draft.sync(from: state)
        #expect(draft.commit(to: state) == nil)
        #expect(!state.hasPendingChanges)
    }

    @Test func theEditedFormulaIsWrittenToItsStep() async throws {
        let state = try await editor()
        var draft = FormulaDraft()
        draft.sync(from: state)
        #expect(draft.text == "= Table.ReverseRows(Source)")
        draft.text = "= Table.FirstN(Source, 1)"
        #expect(draft.commit(to: state) == nil)
        #expect(state.selectedQuery?.steps[1].expression == "Table.FirstN(Source, 1)")
        #expect(draft.text == "= Table.FirstN(Source, 1)")
    }

    @Test(arguments: ["chọn bước khác", "lệnh Ribbon", "chọn truy vấn khác"])
    func aDraftFromAnotherStepIsNeverWritten(change: String) async throws {
        let state = try await editor()
        var draft = FormulaDraft()
        draft.sync(from: state)
        draft.text = "= Table.FirstN(Source, 1)"
        switch change {
        case "chọn bước khác": state.selectStep(0)
        case "lệnh Ribbon": #expect(state.perform(.removeColumns(["B"])) == .applied)
        default: state.selectQuery(try #require(state.queries.first { $0.name == "Other" }).id)
        }
        let before = expressions(state)
        #expect(draft.commit(to: state) == nil)
        #expect(expressions(state) == before, "\(change): chữ của bước cũ đã ghi đè bước đang chọn")
        let index = try #require(state.selectedStepIndex)
        let current = try #require(state.selectedQuery?.steps[index])
        #expect(draft.text == "= " + current.expression)
    }

    /// V-3: như Desktop, công thức sai cú pháp được ghi vào bước nên không mất khi đổi bước.
    @Test func anInvalidFormulaIsWrittenToItsStepAndKeepsTheTypedText() async throws {
        let state = try await editor()
        var draft = FormulaDraft()
        draft.sync(from: state)
        draft.text = "= Table.FirstN(Source,"
        #expect(draft.commit(to: state) == nil)
        #expect(draft.text == "= Table.FirstN(Source,")
        #expect(state.selectedQuery?.steps[1].expression == "Table.FirstN(Source,")
        state.selectStep(0)
        draft.sync(from: state)
        state.selectStep(1)
        draft.sync(from: state)
        #expect(draft.text == "= Table.FirstN(Source,")
    }
}
