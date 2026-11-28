import Testing
@testable import BIPro

@Suite("PhaseK — K1R-B01: Kiểm cú pháp Advanced Editor")
@MainActor
struct AdvancedEditorModelTests {
    @Test("Mã M hợp lệ hiện trạng thái không có lỗi cú pháp")
    func validExpressionShowsNoErrors() {
        let source = """
        let
            Source = #table({"Qty"}, {{1}, {2}}),
            Staged = Source
        in
            Staged
        """
        let model = AdvancedEditorModel(initialSource: source, debounceDuration: .milliseconds(10))
        #expect(model.status == .valid)
        #expect(model.showsNoSyntaxErrorsBadge)
        #expect(model.displayedError == nil)
    }

    @Test("Mã M sai cú pháp báo dòng và cột, không hiện nhãn không có lỗi")
    func syntaxErrorReportsLineAndColumn() {
        let invalid = """
        let
            Source = #table({"Qty"}, {{1}}),
            Staged =
        in
            Staged
        """
        let model = AdvancedEditorModel(initialSource: invalid, debounceDuration: .milliseconds(10))
        guard case .syntaxError(let line, let column, let message) = model.status else {
            Issue.record("Mong đợi syntaxError nhưng nhận \(model.status)")
            return
        }
        #expect(line >= 1)
        #expect(column >= 1)
        #expect(!message.isEmpty)
        #expect(!model.showsNoSyntaxErrorsBadge)
        let displayed = model.displayedError ?? ""
        #expect(displayed.contains("\(line)") && displayed.contains("\(column)"))
    }

    @Test("Mã M rỗng hoặc toàn khoảng trắng không hiện 'Không có lỗi cú pháp'")
    func emptySourceIsNotValid() {
        for empty in ["", "   \n\t  "] {
            let model = AdvancedEditorModel(initialSource: empty, debounceDuration: .milliseconds(10))
            #expect(model.status == .empty)
            #expect(!model.showsNoSyntaxErrorsBadge)
            #expect(model.displayedError != nil)
        }
    }

    @Test("Kết quả sau in không phải bước cuối bị báo lỗi ngữ nghĩa")
    func resultNotLastStepReportsSemanticError() {
        let source = """
        let
            Source = #table({"Qty"}, {{1}}),
            Staged = Source
        in
            Source
        """
        let model = AdvancedEditorModel(initialSource: source, debounceDuration: .milliseconds(10))
        guard case .semanticError(let msg) = model.status else {
            Issue.record("Mong đợi semanticError nhưng nhận \(model.status)")
            return
        }
        #expect(!msg.isEmpty)
        #expect(!model.showsNoSyntaxErrorsBadge)
    }

    @Test("Đang gõ cập nhật lỗi sau độ trễ ngắn và huỷ lần kiểm cũ")
    func debouncedLiveValidationUpdatesAfterShortDelay() async throws {
        let valid = "let\n    Source = #table({\"Qty\"}, {{1}})\nin\n    Source"
        let model = AdvancedEditorModel(initialSource: valid, debounceDuration: .milliseconds(25))
        #expect(model.status == .valid)

        model.updateSource("let\n    Source =\nin\n    Source")
        #expect(model.isValidating)
        try await Task.sleep(for: .milliseconds(60))
        #expect(!model.isValidating)
        if case .syntaxError = model.status {
            #expect(!model.showsNoSyntaxErrorsBadge)
        } else {
            Issue.record("Mong đợi syntaxError sau khi gõ sai nhưng nhận \(model.status)")
        }

        // Gõ sửa lại thành đúng: huỷ tác vụ trung gian và trở về valid
        model.updateSource("")
        model.updateSource(valid)
        try await Task.sleep(for: .milliseconds(60))
        #expect(model.status == .valid)
        #expect(model.showsNoSyntaxErrorsBadge)
    }
}
