import XCTest

/// Power Query (Home ▸ Transform data): mở editor, Advanced Editor (Esc/Enter, M sai), Close & Apply, Close (Esc) (Phase I, US8, T088).
/// Mã ca: UI-PQ-001 (Close & Apply), UI-PQ-002 (Esc đóng), UI-PQ-003 (Advanced Editor Esc/Done), UI-PQ-004 (M sai), UI-PQ-005 (⌘Z/⇧⌘Z ở Applied Steps),
/// UI-PQ-006/007 (NB-013: Advanced Editor, Custom Column giữ dấu nháy thẳng), UI-PQ-008 (bước Text/Date/Replace Errors/Split)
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

    /// UI-PQ-006 (NB-013): gõ chuỗi M có dấu nháy kép vào Advanced Editor, chữ giữ nguyên `"` (không đổi thành “ ”).
    /// Không bấm Done: app cố ý từ chối thay các bước nguồn bị khoá; Esc đóng.
    func testAdvancedEditorKeepsStraightQuotes() throws {
        _ = try openEditor()
        XCTAssertTrue(advancedButton.waitUntilExists(Timeouts.ui), "Không thấy nút Advanced Editor")
        advancedButton.click()
        let done = app.buttons["Done"].firstMatch
        XCTAssertTrue(done.waitUntilExists(Timeouts.dialog))
        let editor = app.textViews.firstMatch
        XCTAssertTrue(editor.waitUntilExists(Timeouts.ui), "Không thấy ô soạn M")
        editor.click()
        app.typeKey("a", modifierFlags: .command)
        let source = "let a = \"x\" in a"
        editor.typeText(source)
        XCTAssertEqual(editor.value as? String, source, "Advanced Editor đổi dấu nháy khi gõ")
        app.typeKey(XCUIKeyboardKey.escape.rawValue, modifierFlags: [])
        XCTAssertTrue(done.waitUntilGone(Timeouts.dialog), "Esc không đóng Advanced Editor")
    }

    /// UI-PQ-007 (NB-013): ô công thức của Custom Column giữ nguyên dấu nháy kép.
    func testCustomColumnFormulaKeepsStraightQuotes() throws {
        _ = try openEditor()
        let tab = app.buttons["Add Column"].firstMatch
        XCTAssertTrue(tab.waitUntilExists(Timeouts.ui), "Không thấy tab Add Column của editor")
        tab.click()
        let custom = app.buttons["Custom Column"].firstMatch
        XCTAssertTrue(custom.waitUntilExists(Timeouts.ui), "Không thấy nút Custom Column")
        custom.click()
        let editor = app.textViews.firstMatch
        XCTAssertTrue(editor.waitUntilExists(Timeouts.dialog), "Không thấy ô công thức Custom Column")
        editor.click()
        let formula = "\"a\" & \"b\""
        editor.typeText(formula)
        XCTAssertEqual(editor.value as? String, formula, "Ô công thức Custom Column đổi dấu nháy khi gõ")
        app.typeKey(XCUIKeyboardKey.escape.rawValue, modifierFlags: [])
        XCTAssertTrue(editor.waitUntilGone(Timeouts.dialog), "Esc không đóng hộp Custom Column")
    }

    private func stepLabel(_ name: String) -> XCUIElement {
        app.staticTexts.matching(NSPredicate(format: "value == %@ OR label == %@", name, name)).firstMatch
    }

    /// Chọn một cột ở lưới xem trước bằng cách bấm chữ tiêu đề cột.
    private func selectColumn(_ name: String) {
        let header = app.staticTexts.matching(NSPredicate(format: "value == %@ OR label == %@", name, name)).firstMatch
        XCTAssertTrue(header.waitUntilExists(Timeouts.ui), "Không thấy tiêu đề cột \(name)")
        header.click()
    }

    /// Mở menu của Ribbon editor (Format, Split Column, Date) rồi chọn mục. Menu kiểu `borderlessButton` lộ ra là menuButton,
    /// popUpButton hoặc chỉ chữ của nhãn tuỳ phiên bản: thử lần lượt.
    private func menu(_ title: String, item: String) {
        let match = NSPredicate(format: "label == %@ OR title == %@ OR value == %@", title, title, title)
        let candidates = [app.menuButtons.matching(match).firstMatch, app.popUpButtons.matching(match).firstMatch,
                          app.staticTexts.matching(match).firstMatch]
        XCTAssertTrue(waitFor(Timeouts.ui) { candidates.contains { $0.exists } }, "Không thấy menu \(title)")
        guard let button = candidates.first(where: { $0.exists }) else { return }
        button.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).click()   // menu trong thẻ cuộn: XCUITest báo "not hittable"
        let entry = app.menuItems[item].firstMatch
        XCTAssertTrue(entry.waitUntilExists(Timeouts.ui), "Menu \(title) không có mục \(item) (menu tắt hoặc bấm trượt)")
        entry.click()
    }

    /// UI-PQ-008: bước Text (UPPERCASE), Date (Year), Replace Errors và Split Column vào Applied Steps; hộp tham số nhận Enter (OK).
    func testTextDateReplaceErrorsSplitSteps() throws {
        _ = try openEditor()
        let transform = app.buttons["Transform"].firstMatch
        XCTAssertTrue(transform.waitUntilExists(Timeouts.ui), "Không thấy tab Transform của editor")
        transform.click()

        selectColumn("Product")
        menu("Format", item: "UPPERCASE")
        XCTAssertTrue(stepLabel("Uppercased Text").waitUntilExists(Timeouts.load), "UPPERCASE không thêm bước Uppercased Text")

        selectColumn("OrderDate")
        menu("Date", item: "Year")
        XCTAssertTrue(stepLabel("Extracted Year").waitUntilExists(Timeouts.load), "Date ▸ Year không thêm bước Extracted Year")

        selectColumn("Qty")
        let replace = app.buttons["Replace Errors"].firstMatch
        XCTAssertTrue(replace.waitUntil("isEnabled == true", timeout: Timeouts.ui), "Replace Errors không bật khi đã chọn cột")
        replace.click()
        XCTAssertTrue(app.buttons["OK"].firstMatch.waitUntilExists(Timeouts.dialog), "Replace Errors không mở hộp tham số")
        app.typeKey(XCUIKeyboardKey.return.rawValue, modifierFlags: [])
        XCTAssertTrue(stepLabel("Replaced Errors").waitUntilExists(Timeouts.load), "Replace Errors không thêm bước Replaced Errors")

        selectColumn("Region")
        menu("Split Column", item: "By Delimiter…")
        XCTAssertTrue(app.buttons["OK"].firstMatch.waitUntilExists(Timeouts.dialog), "Split Column không mở hộp tham số")
        app.typeKey(XCUIKeyboardKey.return.rawValue, modifierFlags: [])
        XCTAssertTrue(stepLabel("Split Column by Delimiter").waitUntilExists(Timeouts.load), "Split không thêm bước Split Column by Delimiter")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "value == 'Region.2' OR label == 'Region.2'")).firstMatch.waitUntilExists(Timeouts.ui),
                      "Tách Region theo dấu cách mà không có cột Region.2")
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
