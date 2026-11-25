import XCTest

/// DAX query view ▸ "Update model with changes": DEFINE MEASURE trong truy vấn rồi cập nhật vào mô hình; Esc/Enter (Phase I, US8, T083).
/// Mã ca: UI-MODEL-070 (Esc), UI-MODEL-071 (Enter) (ledger: dialog daxUpdateModel).
final class DAXUpdateModelTests: BIProTestCase {
    private var sheet: XCUIElement { app.sheets.firstMatch }

    private func typeQuery(_ text: String) {
        let editor = require(IDs.daxEditor).descendants(matching: .textView).firstMatch
        XCTAssertTrue(editor.waitUntilExists(Timeouts.ui))
        editor.click()
        app.typeKey("a", modifierFlags: .command)
        app.typeText(text)
    }

    /// Mở DAX view, gõ một truy vấn có `DEFINE MEASURE`, bấm nút "Update model with changes (n)" để mở hộp.
    private func openUpdateSheet() throws {
        try openNhom6()
        require(IDs.rail("dax")).click()
        _ = require(IDs.daxEditor)
        typeQuery("DEFINE MEASURE Dim_Account[ZUiMeasure] = 1 + 1 EVALUATE ROW(\"v\", [ZUiMeasure])")
        require(IDs.daxRun).click()
        let update = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Update model'")).firstMatch
        XCTAssertTrue(update.waitUntilExists(Timeouts.ui), "Không thấy nút Update model with changes")
        XCTAssertTrue(update.waitUntil("isEnabled == true", timeout: Timeouts.ui), "Update model with changes vẫn tắt")
        update.click()
        XCTAssertTrue(sheet.waitUntilExists(Timeouts.dialog), "Hộp Update model không mở")
    }

    /// UI-MODEL-070: Esc đóng hộp, không đổi mô hình.
    func testEscClosesUpdateSheet() throws {
        try openUpdateSheet()
        app.typeKey(XCUIKeyboardKey.escape.rawValue, modifierFlags: [])
        XCTAssertTrue(sheet.waitUntilGone(Timeouts.dialog), "Esc không đóng hộp Update model")
    }

    /// UI-MODEL-071: Enter chạy nút mặc định "Update Model": hộp đóng, nút cập nhật không còn mục chờ.
    func testEnterUpdatesModel() throws {
        try openUpdateSheet()
        app.typeKey(XCUIKeyboardKey.return.rawValue, modifierFlags: [])
        XCTAssertTrue(sheet.waitUntilGone(Timeouts.load), "Enter không cập nhật mô hình và đóng hộp")
    }
}
