import XCTest

/// Mark as date table (Table tools): bảng ngày hợp lệ, cột trùng ngày, bảng không có cột ngày; Esc/Enter (Phase I, US8, T084).
/// Mã ca: UI-MODEL-030…033 (ledger: model-mark-date-table, dialog markAsDateTable).
final class DateTableTests: BIProTestCase {
    private var sheet: XCUIElement { app.sheets.firstMatch }

    private func openDialog(forTable table: String) throws {
        try openNhom6()
        require(IDs.rail("table")).click()
        XCTAssertTrue(element(IDs.rail("table")).waitUntil("isSelected == true", timeout: Timeouts.ui))
        require(IDs.dataPaneTable(table)).coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).click()
        let tab = require(IDs.ribbonTab("tableTools"))
        if !tab.isSelected { tab.click() }
        let button = app.buttons["Mark as date table"].firstMatch
        XCTAssertTrue(button.waitUntilExists(Timeouts.ui), "Không thấy nút Mark as date table")
        XCTAssertTrue(button.waitUntil("isEnabled == true", timeout: Timeouts.ui), "Mark as date table vẫn tắt")
        button.click()
        XCTAssertTrue(sheet.waitUntilExists(Timeouts.dialog), "Hộp Mark as date table không mở")
    }

    private func toggle() -> XCUIElement { sheet.checkBoxes.firstMatch }

    private func text(containing needle: String) -> XCUIElement {
        sheet.staticTexts.matching(NSPredicate(format: "value CONTAINS %@ OR label CONTAINS %@", needle, needle)).firstMatch
    }

    /// UI-MODEL-030: Dim_Date (cột ngày duy nhất): bật, Enter (Save) lưu và đóng; mở lại thì công tắc đang bật.
    func testMarkValidDateTableWithEnter() throws {
        try openDialog(forTable: "Dim_Date")
        if (toggle().value as? Int ?? 0) == 0 { toggle().click() }
        app.typeKey(XCUIKeyboardKey.return.rawValue, modifierFlags: [])
        XCTAssertTrue(sheet.waitUntilGone(Timeouts.load), "Enter không lưu và đóng hộp (Dim_Date)")
        let button = app.buttons["Mark as date table"].firstMatch
        button.click()
        XCTAssertTrue(sheet.waitUntilExists(Timeouts.dialog))
        XCTAssertEqual(toggle().value as? Int, 1, "Mở lại mà công tắc bảng ngày không còn bật")
        app.typeKey(XCUIKeyboardKey.escape.rawValue, modifierFlags: [])
        XCTAssertTrue(sheet.waitUntilGone(Timeouts.dialog), "Esc không đóng hộp")
    }

    /// UI-MODEL-031: Dim_Account có ngày trùng: Save báo lỗi "duplicate", hộp vẫn mở; Esc đóng.
    func testDuplicateDatesAreRejected() throws {
        try openDialog(forTable: "Dim_Account")
        if (toggle().value as? Int ?? 0) == 0 { toggle().click() }
        sheet.buttons["Save"].firstMatch.click()
        XCTAssertTrue(text(containing: "duplicate").waitUntilExists(Timeouts.load), "Cột ngày trùng mà không báo lỗi duplicate")
        XCTAssertTrue(sheet.exists, "Hộp đóng dù lưu bị từ chối")
        app.typeKey(XCUIKeyboardKey.escape.rawValue, modifierFlags: [])
        XCTAssertTrue(sheet.waitUntilGone(Timeouts.dialog), "Esc không đóng hộp")
    }

    /// UI-MODEL-032: bảng không có cột ngày (Dim_Trans_Type): bật công tắc báo "no Date/DateTime columns".
    func testTableWithoutDateColumnExplains() throws {
        try openDialog(forTable: "Dim_Trans_Type")
        if (toggle().value as? Int ?? 0) == 0 { toggle().click() }
        XCTAssertTrue(text(containing: "no Date/DateTime columns").waitUntilExists(Timeouts.ui), "Không có thông báo bảng thiếu cột ngày")
        app.typeKey(XCUIKeyboardKey.escape.rawValue, modifierFlags: [])
        XCTAssertTrue(sheet.waitUntilGone(Timeouts.dialog))
    }
}
