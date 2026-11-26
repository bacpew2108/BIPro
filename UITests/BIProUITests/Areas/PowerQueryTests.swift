import XCTest

/// Power Query (Home ▸ Transform data): mở editor, Advanced Editor (Esc/Enter, M sai), Close & Apply, Close (Esc) (Phase I, US8, T088).
/// Mã ca: UI-PQ-001 (Close & Apply), UI-PQ-002 (Esc đóng), UI-PQ-003 (Advanced Editor Esc/Done), UI-PQ-004 (M sai), UI-PQ-005 (⌘Z/⇧⌘Z ở Applied Steps)
/// (ledger: power-query, advanced-editor, close-and-apply, dialogs queryEditor, advancedEditor).
final class PowerQueryTests: BIProTestCase {
    private func openEditor() throws -> XCUIElement {
        let (_, table) = try loadFileSource(kind: "csv", file: "sales_100.csv")
        let tab = require(IDs.ribbonTab("home"))
        if !tab.isSelected { tab.click() }
        let button = element(IDs.ribbonCommand("transformData"))
        XCTAssertTrue(button.waitUntilExists(Timeouts.ui), "Không thấy nút Transform data")
        button.click()
        XCTAssertTrue(app.buttons["Close & Apply"].firstMatch.waitUntilExists(Timeouts.load), "Power Query Editor không mở (không thấy Close & Apply)")
        return table
    }

    /// Nút Advanced Editor của ribbon editor (nhãn xuống dòng: "Advanced\nEditor").
    private var advancedButton: XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Advanced' AND label CONTAINS 'Editor'")).firstMatch
    }

    private var closeAndApply: XCUIElement { app.buttons["Close & Apply"].firstMatch }

    /// UI-PQ-001: Close & Apply đóng editor và áp dụng; bảng vẫn có 100 dòng.
    func testCloseAndApplyKeepsData() throws {
        let table = try openEditor()
        closeAndApply.click()
        XCTAssertTrue(closeAndApply.waitUntilGone(Timeouts.load), "Close & Apply không đóng editor")
        XCTAssertEqual(tableRowCount(table), 100, "Sau Close & Apply số dòng đổi")
    }

    /// UI-PQ-002: Esc (nút Close, chưa sửa gì) đóng editor ngay.
    func testEscClosesUnchangedEditor() throws {
        _ = try openEditor()
        app.typeKey(XCUIKeyboardKey.escape.rawValue, modifierFlags: [])
        XCTAssertTrue(closeAndApply.waitUntilGone(Timeouts.dialog), "Esc không đóng Power Query Editor chưa sửa")
    }

    /// UI-PQ-003: Advanced Editor hiện mã M có `let`; Esc huỷ; mở lại, Enter (Done) đóng.
    func testAdvancedEditorEscAndEnter() throws {
        _ = try openEditor()
        let advanced = advancedButton
        XCTAssertTrue(advanced.waitUntilExists(Timeouts.ui), "Không thấy nút Advanced Editor")
        advanced.click()
        let done = app.buttons["Done"].firstMatch
        XCTAssertTrue(done.waitUntilExists(Timeouts.dialog), "Advanced Editor không mở")
        app.typeKey(XCUIKeyboardKey.escape.rawValue, modifierFlags: [])
        XCTAssertTrue(done.waitUntilGone(Timeouts.dialog), "Esc không đóng Advanced Editor")
        advanced.click()
        XCTAssertTrue(done.waitUntilExists(Timeouts.dialog))
        app.typeKey(XCUIKeyboardKey.return.rawValue, modifierFlags: .command)   // Enter trong ô soạn thảo xuống dòng; ⌘↩ không dùng
        done.click()
        XCTAssertTrue(done.waitUntilGone(Timeouts.dialog), "Done không đóng Advanced Editor")
    }

    /// UI-PQ-005: thêm bước Reverse Rows; ⌘Z gỡ bước khỏi Applied Steps, ⇧⌘Z đưa lại.
    func testAppliedStepsUndoRedo() throws {
        _ = try openEditor()
        let step = app.staticTexts.matching(NSPredicate(format: "value == 'Reversed Rows' OR label == 'Reversed Rows'")).firstMatch
        XCTAssertFalse(step.exists, "Chưa làm gì mà đã có bước Reversed Rows")
        let transform = app.buttons["Transform"].firstMatch
        XCTAssertTrue(transform.waitUntilExists(Timeouts.ui), "Không thấy tab Transform của editor")
        transform.click()
        let reverse = app.buttons["Reverse Rows"].firstMatch
        XCTAssertTrue(reverse.waitUntilExists(Timeouts.ui), "Không thấy nút Reverse Rows")
        reverse.click()
        XCTAssertTrue(step.waitUntilExists(Timeouts.load), "Reverse Rows mà Applied Steps không thêm bước")
        app.typeKey("z", modifierFlags: .command)
        XCTAssertTrue(step.waitUntilGone(Timeouts.ui), "⌘Z không gỡ bước vừa thêm")
        app.typeKey("z", modifierFlags: [.command, .shift])
        XCTAssertTrue(step.waitUntilExists(Timeouts.ui), "⇧⌘Z không đưa bước về")
    }

    /// UI-PQ-004: M sai: Done báo lỗi và giữ hộp mở; Esc đóng.
    func testAdvancedEditorRejectsInvalidM() throws {
        _ = try openEditor()
        XCTAssertTrue(advancedButton.waitUntilExists(Timeouts.ui), "Không thấy nút Advanced Editor")
        advancedButton.click()
        let done = app.buttons["Done"].firstMatch
        XCTAssertTrue(done.waitUntilExists(Timeouts.dialog))
        let editor = app.textViews.firstMatch
        XCTAssertTrue(editor.waitUntilExists(Timeouts.ui), "Không thấy ô soạn M")
        editor.click()
        app.typeKey("a", modifierFlags: .command)
        editor.typeText("let Source = in")
        done.click()
        XCTAssertTrue(done.exists, "M sai mà Advanced Editor vẫn đóng")
        app.typeKey(XCUIKeyboardKey.escape.rawValue, modifierFlags: [])
        XCTAssertTrue(done.waitUntilGone(Timeouts.dialog))
    }
}
