import XCTest

/// Quick Measure (Home ▸ Quick measure): 8 mẫu, mỗi mẫu một lần tạo; Esc huỷ; Enter tạo (Phase I, US8, T083).
/// Mã ca: UI-MODEL-020…022 (ledger: model-quick-measure, dialog quickMeasure).
final class QuickMeasureTests: BIProTestCase {
    static let templates = ["Year-to-date total", "Running total", "Rolling average", "% of grand total",
                            "Filtered value", "Weighted average", "Year-over-year % change", "Division"]

    private var sheet: XCUIElement { app.sheets.firstMatch }

    private func openSheet() {
        let button = app.buttons["Quick measure"].firstMatch
        XCTAssertTrue(button.waitUntilExists(Timeouts.ui), "Không thấy nút Quick measure")
        button.click()
        XCTAssertTrue(sheet.waitUntilExists(Timeouts.dialog), "Hộp Quick Measure không mở")
    }

    private func pickColumn(matching predicate: NSPredicate) {
        let picker = sheet.popUpButtons.element(boundBy: 3)
        XCTAssertTrue(picker.waitUntilExists(Timeouts.ui), "Không thấy ô chọn cột")
        picker.click()
        let item = app.menuItems.matching(predicate).firstMatch
        XCTAssertTrue(item.waitUntilExists(Timeouts.dialog), "Không thấy cột \(predicate)")
        item.click()
    }

    private func pickDateColumn() {
        pickColumn(matching: NSPredicate(format: "title BEGINSWITH 'Dim_Date['"))
    }

    private func choose(template: String) {
        let calc = sheet.popUpButtons.firstMatch
        XCTAssertTrue(calc.waitUntilExists(Timeouts.quick))
        calc.click()
        let item = app.menuItems[template].firstMatch
        XCTAssertTrue(item.waitUntilExists(Timeouts.dialog), "Không thấy mẫu \(template)")
        item.click()
    }

    /// Chữ lỗi đỏ của hộp (nếu có): thông báo từ engine DAX.
    private func errorText() -> String {
        let texts = sheet.staticTexts.allElementsBoundByIndex.map { ($0.value as? String) ?? $0.label }
        return texts.first { $0.contains("unknown function") || $0.contains("isn't") || $0.contains("can't") || $0.contains("missing") }
            ?? "texts: " + texts.suffix(4).joined(separator: " / ")
    }

    /// UI-MODEL-020: mỗi mẫu tạo được measure khi điền cột và giá trị mà phép tính cần.
    func testAllEightTemplatesCreateAMeasure() throws {
        try openNhom6()
        for template in Self.templates {
            openSheet()
            choose(template: template)
            if ["Year-to-date total", "Rolling average", "Year-over-year % change"].contains(template) { pickDateColumn() }
            let create = sheet.buttons["Create Measure"].firstMatch
            if template == "Filtered value" || template == "Weighted average" {
                XCTAssertFalse(create.isEnabled, "Mẫu \(template) phải chờ đủ thông tin")
            }
            if ["Running total", "Filtered value", "Weighted average"].contains(template) {
                pickColumn(matching: NSPredicate(format: "title == 'Dim_Trans_Type[operation]'"))
            }
            if template == "Filtered value" {
                let filter = sheet.textFields.firstMatch
                filter.click()
                filter.typeText("Cash Withdrawal")
            }
            XCTAssertTrue(create.waitUntil("isEnabled == true", timeout: Timeouts.ui), "Mẫu \(template): nút Create Measure vẫn tắt")
            create.click()
            XCTAssertTrue(sheet.waitUntilGone(2 * Timeouts.ui), "Mẫu \(template): \(errorText())")
            print("QM|\(template)|ok|")
        }
    }

    /// UI-MODEL-021: Esc huỷ hộp; không tạo gì.
    func testEscCancels() throws {
        try openNhom6()
        openSheet()
        app.typeKey(XCUIKeyboardKey.escape.rawValue, modifierFlags: [])
        XCTAssertTrue(sheet.waitUntilGone(Timeouts.dialog), "Esc không đóng hộp Quick Measure")
    }

    /// UI-MODEL-022: Enter chạy nút mặc định "Create Measure".
    func testEnterCreates() throws {
        try openNhom6()
        openSheet()
        pickDateColumn()
        XCTAssertTrue(sheet.buttons["Create Measure"].firstMatch.waitUntil("isEnabled == true", timeout: Timeouts.ui))
        app.typeKey(XCUIKeyboardKey.return.rawValue, modifierFlags: [])
        XCTAssertTrue(sheet.waitUntilGone(Timeouts.load), "Enter không tạo measure và đóng hộp")
    }
}
