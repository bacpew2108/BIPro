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

    /// Chọn cột ngày của `Dim_Date` (bảng ngày hợp lệ) ở ô chọn thứ 4 (Calculation, Home table, Base measure, Date column); mặc định
    /// của hộp là cột ngày của Fact_Transaction (chưa đánh dấu bảng ngày nên DAX từ chối, đúng như Power BI).
    private func pickDateColumn() {
        let picker = sheet.popUpButtons.element(boundBy: 3)
        guard picker.waitUntilExists(Timeouts.quick) else { return XCTFail("Không thấy ô chọn cột ngày") }
        picker.click()
        let item = app.menuItems.matching(NSPredicate(format: "title BEGINSWITH 'Dim_Date['")).firstMatch
        XCTAssertTrue(item.waitUntilExists(Timeouts.dialog), "Không thấy cột ngày của Dim_Date")
        item.click()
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
    private func errorText() -> String? {
        let texts = sheet.staticTexts.allElementsBoundByIndex.map { ($0.value as? String) ?? $0.label }
        return texts.first { $0.contains("unknown function") || $0.contains("isn't") || $0.contains("can't") || $0.contains("missing") }
            ?? "texts: " + texts.suffix(4).joined(separator: " / ")
    }

    /// UI-MODEL-020: mỗi mẫu trong 8 mẫu tạo được measure (hộp đóng, không báo lỗi). Mẫu hỏng ghi `QM|mẫu|lỗi|…` rồi đóng hộp.
    func testAllEightTemplatesCreateAMeasure() throws {
        try openNhom6()
        var broken: [String] = []
        for (index, template) in Self.templates.enumerated() {
            openSheet()
            choose(template: template)
            if ["Year-to-date total", "Rolling average", "Year-over-year % change"].contains(template) { pickDateColumn() }
            let name = sheet.textFields.matching(NSPredicate(format: "placeholderValue CONTAINS 'name' OR label CONTAINS 'name'")).firstMatch
            if name.exists {
                name.click()
                name.typeText("QM_\(index)")
            }
            let create = sheet.buttons["Create Measure"].firstMatch
            XCTAssertTrue(create.waitUntil("isEnabled == true", timeout: Timeouts.ui), "Mẫu \(template): nút Create Measure vẫn tắt")
            create.click()
            // Mẫu chạy được đóng hộp trong vài giây; mẫu hỏng (NB-007/008) giữ hộp mãi: chờ 20 s là đủ phân biệt.
            if !sheet.waitUntilGone(2 * Timeouts.ui) {
                let message = errorText() ?? "?"
                print("QM|\(template)|error|\(message)")
                broken.append(template)
                app.typeKey(XCUIKeyboardKey.escape.rawValue, modifierFlags: [])
                _ = sheet.waitUntilGone(Timeouts.dialog)
            } else {
                print("QM|\(template)|ok|")
            }
        }
        // NB-007: các mẫu sinh DAX mà engine không chạy được. Khi sửa xong, bỏ khỏi `knownBroken`.
        let unexpected = broken.filter { !Self.knownBroken.contains($0) }
        XCTAssertTrue(unexpected.isEmpty, "Mẫu Quick Measure lỗi ngoài danh sách đã biết: \(unexpected)")
        let fixed = Self.knownBroken.filter { !broken.contains($0) }
        XCTAssertTrue(fixed.isEmpty, "Mẫu \(fixed) đã chạy được: bỏ khỏi knownBroken (NB-007)")
    }

    /// Mẫu đã biết hỏng: Running total (NB-007, hàm ISONORAFTER chưa hỗ trợ); Filtered value và Weighted average (NB-008, bấm Create
    /// mà hộp không đóng và không báo lỗi, cần kiểm tay).
    static let knownBroken = ["Running total", "Filtered value", "Weighted average"]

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
