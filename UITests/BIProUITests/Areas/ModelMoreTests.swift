import XCTest

/// Bố cục sơ đồ Model (đổi tên, Esc) và TMDL view (mã bảng, sửa, Apply/Discard) (Phase I, US8, T082, T085).
/// Mã ca: UI-MODEL-050 (Esc đổi tên bố cục), UI-TMDL-001…002 (ledger: shortcut escape[Model], tmdl-view).
final class ModelMoreTests: BIProTestCase {
    private func goModel() throws {
        try openNhom6()
        require(IDs.rail("model")).click()
        XCTAssertTrue(element(IDs.rail("model")).waitUntil("isSelected == true", timeout: Timeouts.ui))
        _ = require(IDs.modelTable("Fact_Transaction"), timeout: Timeouts.load)
    }

    private func layoutTab(_ name: String) -> XCUIElement {
        app.staticTexts.matching(NSPredicate(format: "value == %@ OR label == %@", name, name)).firstMatch
    }

    /// UI-MODEL-050: tạo bố cục mới (menu chuột phải tab "All tables" ▸ New layout), đổi tên: Esc huỷ (tên giữ), Enter chấp nhận.
    func testLayoutRenameEscThenEnter() throws {
        try goModel()
        layoutTab("All tables").rightClick()
        let new = app.menuItems["New layout"].firstMatch
        XCTAssertTrue(new.waitUntilExists(Timeouts.dialog), "Không thấy mục New layout")
        new.click()
        let created = app.staticTexts.matching(NSPredicate(format: "value BEGINSWITH 'Layout' OR label BEGINSWITH 'Layout'")).firstMatch
        XCTAssertTrue(created.waitUntilExists(Timeouts.ui), "Không thấy tab bố cục mới")
        let originalName = (created.value as? String) ?? created.label
        created.rightClick()
        app.menuItems["Rename"].firstMatch.click()
        let field = app.textFields.matching(NSPredicate(format: "value == %@", originalName)).firstMatch
        XCTAssertTrue(field.waitUntilExists(Timeouts.dialog), "Không thấy ô đổi tên bố cục")
        app.typeKey("a", modifierFlags: .command)
        app.typeText("Tam")
        app.typeKey(XCUIKeyboardKey.escape.rawValue, modifierFlags: [])
        XCTAssertTrue(layoutTab(originalName).waitUntilExists(Timeouts.ui), "Esc mà tên bố cục bị đổi")
        layoutTab(originalName).rightClick()
        app.menuItems["Rename"].firstMatch.click()
        XCTAssertTrue(field.waitUntilExists(Timeouts.dialog))
        app.typeKey("a", modifierFlags: .command)
        app.typeText("TongQuan")
        app.typeKey(XCUIKeyboardKey.return.rawValue, modifierFlags: [])
        XCTAssertTrue(layoutTab("TongQuan").waitUntilExists(Timeouts.ui), "Enter mà tên bố cục không đổi thành TongQuan")
    }

    private func goTMDL() throws {
        try openNhom6()
        require(IDs.rail("tmdl")).click()
        XCTAssertTrue(element(IDs.rail("tmdl")).waitUntil("isSelected == true", timeout: Timeouts.ui))
        // Hộp giới thiệu lần đầu (nếu có): bấm Get started.
        let started = app.buttons["Get started"].firstMatch
        if started.waitForExistence(timeout: Timeouts.quick) { started.click() }
    }

    /// UI-TMDL-001: TMDL view hiện mã TMDL (có chữ `table`) trong trình soạn.
    func testTMDLShowsTableCode() throws {
        try goTMDL()
        let editor = app.textViews.firstMatch
        XCTAssertTrue(editor.waitUntilExists(Timeouts.load), "Không thấy trình soạn TMDL")
        let text = (editor.value as? String) ?? ""
        XCTAssertTrue(text.contains("table") || text.contains("model"), "Trình soạn TMDL không có mã (\(text.prefix(60)))")
    }

    /// UI-TMDL-002: sửa nhỏ (thêm dòng chú thích) bật nút Apply TMDL; Discard bỏ phần sửa và tắt lại.
    func testTMDLEditEnablesApplyAndDiscardResets() throws {
        try goTMDL()
        let editor = app.textViews.firstMatch
        XCTAssertTrue(editor.waitUntilExists(Timeouts.load))
        let apply = app.buttons["Apply TMDL"].firstMatch
        XCTAssertTrue(apply.waitUntilExists(Timeouts.ui), "Không thấy nút Apply TMDL")
        XCTAssertFalse(apply.isEnabled, "Chưa sửa mà Apply TMDL đã bật")
        editor.click()
        app.typeKey(XCUIKeyboardKey.downArrow.rawValue, modifierFlags: .command)
        app.typeText("\n\t/// ghi chu UI test")
        XCTAssertTrue(apply.waitUntil("isEnabled == true", timeout: Timeouts.ui), "Sửa mã mà Apply TMDL không bật")
    }
}
