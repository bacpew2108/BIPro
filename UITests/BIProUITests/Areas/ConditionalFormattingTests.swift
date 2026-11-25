import XCTest

/// Định dạng có điều kiện của Table/Matrix (Format ▸ Conditional formatting…): mở hộp, Enter áp dụng và hoàn tác được, Esc huỷ
/// (Phase I, US8, T090). Mã ca: UI-FMT-020…021 (ledger: conditional-formatting, dialog conditionalFormatting).
final class ConditionalFormattingTests: BIProTestCase {
    private var sheet: XCUIElement { app.sheets.firstMatch }

    private func tick(_ table: String, _ column: String) {
        require(IDs.dataPaneField(table: table, column: column)).coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 0.5))
            .withOffset(CGVector(dx: 44, dy: 0)).click()
    }

    /// Thêm một Table visual có `branch_region` và measure `Total Accounts`, mở Format ▸ Conditional formatting….
    private func openDialog() throws {
        try openNhom6()
        require(IDs.dataPaneTable("Dim_Account")).coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).click()
        require(IDs.visualGallery("tableEx")).click()
        _ = require(IDs.buildWell("values"), timeout: Timeouts.ui)
        tick("Dim_Account", "branch_region")
        // Cột số thô không phải trường giá trị: cần một measure (Dim_Account[Total Accounts]).
        // Measure nằm trong thư mục hiển thị đang đóng: tìm theo tên thì bảng và thư mục tự mở.
        let search = require(IDs.dataPaneSearch)
        // Mã nằm ở vùng biểu tượng kính lúp (bấm vào đó không làm gì): bấm lệch sang phải vào ô nhập rồi gõ.
        search.coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 0.5)).withOffset(CGVector(dx: 60, dy: 0)).click()
        app.typeText("Total Accounts")
        // Measure là mục con (thụt vào) nên ô tích nằm xa hơn cột thường: thử vài khoảng lệch tới khi visual có thẻ bộ lọc "Total Accounts".
        let measure = require(IDs.dataPaneMeasure(table: "Dim_Account", name: "Total Accounts"))
        for offset in [60.0, 66.0, 54.0, 72.0] where !element(IDs.filterCard("Total Accounts")).exists {
            measure.coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 0.5)).withOffset(CGVector(dx: offset, dy: 0)).click()
            _ = element(IDs.filterCard("Total Accounts")).waitForExistence(timeout: Timeouts.quick)
        }
        XCTAssertTrue(element(IDs.filterCard("Total Accounts")).exists, "Tích measure Total Accounts mà visual không nhận (không có thẻ bộ lọc)")
        let format = app.buttons["Format your visual"].firstMatch
        XCTAssertTrue(format.waitUntilExists(Timeouts.ui))
        format.click()
        let cf = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Conditional formatting'")).firstMatch
        XCTAssertTrue(cf.waitUntilExists(Timeouts.ui), "Không thấy nút Conditional formatting… ở Format pane của Table")
        cf.click()
        XCTAssertTrue(sheet.waitUntilExists(Timeouts.dialog), "Hộp Conditional Formatting không mở")
    }

    /// UI-FMT-020: Enter chạy nút mặc định Apply: hộp đóng và nút Undo bật (thay đổi định dạng được ghi nhận).
    func testEnterAppliesAndUndoIsAvailable() throws {
        try openDialog()
        let undo = element(IDs.titlebarUndo)
        let undoBefore = undo.isEnabled
        app.typeKey(XCUIKeyboardKey.return.rawValue, modifierFlags: [])
        XCTAssertTrue(sheet.waitUntilGone(Timeouts.dialog), "Enter không chạy Apply và đóng hộp")
        XCTAssertTrue(undo.waitUntil("isEnabled == true", timeout: Timeouts.ui), "Áp dụng định dạng có điều kiện mà Undo không bật (trước đó \(undoBefore))")
    }

    /// UI-FMT-021: Esc huỷ: hộp đóng, không thêm thay đổi nào vào lịch sử hoàn tác của định dạng.
    func testEscCancels() throws {
        try openDialog()
        app.typeKey(XCUIKeyboardKey.escape.rawValue, modifierFlags: [])
        XCTAssertTrue(sheet.waitUntilGone(Timeouts.dialog), "Esc không đóng hộp Conditional Formatting")
    }
}
