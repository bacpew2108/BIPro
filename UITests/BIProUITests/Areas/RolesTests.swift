import XCTest

/// RLS: tạo vai trò + bộ lọc DAX, xem báo cáo dưới vai trò (số liệu đổi), dừng xem (Phase I, US8, T084).
/// Mã ca: UI-MODEL-040…043 (ledger: model-manage-roles, model-view-as, dialogs manageRoles, viewAsRole).
final class RolesTests: BIProTestCase {
    private var sheet: XCUIElement { app.sheets.firstMatch }

    private func modelingButton(_ label: String) -> XCUIElement {
        let tab = require(IDs.ribbonTab("modeling"))
        if !tab.isSelected { tab.click() }
        let button = app.buttons[label].firstMatch
        XCTAssertTrue(button.waitUntilExists(Timeouts.ui), "Không thấy nút \(label)")
        return button
    }

    private func total() -> String {
        guard let card = visual(labelPrefix: "Card: Tổng khiếu nại", timeout: Timeouts.ui) else { return "?" }
        return card.descendants(matching: .staticText).allElementsBoundByIndex
            .map { $0.label.isEmpty ? ($0.value as? String ?? "") : $0.label }.first(where: { !$0.isEmpty }) ?? "?"
    }

    /// Tạo vai trò `RLS_Test` với bộ lọc `expression` trên bảng `table` rồi lưu.
    private func createRole(table: String = "Fact_CRM_Complaint", expression: String = "Fact_CRM_Complaint[days_to_company] > 5") {
        modelingButton("Manage roles").click()
        XCTAssertTrue(sheet.waitUntilExists(Timeouts.dialog), "Hộp Manage roles không mở")
        sheet.buttons.matching(identifier: "plus").firstMatch.click()
        let name = sheet.textFields["e.g. NorthRegion"].firstMatch
        XCTAssertTrue(name.waitUntilExists(Timeouts.ui), "Không thấy ô tên vai trò")
        name.click()
        app.typeKey("a", modifierFlags: .command)
        name.typeText("RLS_Test")
        sheet.staticTexts[table].firstMatch.click()
        let editor = sheet.textViews.firstMatch
        XCTAssertTrue(editor.waitUntilExists(Timeouts.ui), "Không thấy ô biểu thức lọc")
        editor.click()
        editor.typeText(expression)
        XCTAssertEqual(editor.value as? String, expression, "Ô biểu thức lọc tự đổi chữ vừa gõ (nháy cong, gạch dài…)")
        sheet.buttons["Save Roles"].firstMatch.click()
        XCTAssertTrue(sheet.waitUntilGone(Timeouts.load), "Save Roles không đóng hộp (lỗi lưu vai trò?)")
    }

    /// Danh sách vai trò của View as cao tối đa 220 pt (≈4 vai trò): vai trò thứ 5 phải cuộn xuống mới thấy.
    private func reveal(_ row: XCUIElement) {
        let scroll = sheet.scrollViews.firstMatch
        var tries = 0
        while !(sheet.frame.contains(row.frame) && scroll.frame.contains(row.frame)) && tries < 10 {
            scroll.scroll(byDeltaX: 0, deltaY: row.frame.minY > scroll.frame.midY ? -80 : 80)
            tries += 1
        }
    }

    /// UI-MODEL-040: tạo vai trò, View as ▸ chọn vai trò ▸ Apply làm số liệu đổi; Stop viewing trả lại.
    func testCreateRoleViewAsAndStop() throws {
        try openNhom6()
        let before = total()
        XCTAssertNotEqual(before, "?")
        createRole()
        modelingButton("View as").click()
        XCTAssertTrue(sheet.waitUntilExists(Timeouts.dialog), "Hộp View as không mở")
        let row = sheet.buttons.matching(NSPredicate(format: "label CONTAINS 'RLS_Test'")).firstMatch
        XCTAssertTrue(row.waitUntilExists(Timeouts.ui), "View as không liệt kê vai trò RLS_Test")
        reveal(row)
        row.click()
        sheet.buttons["Apply"].firstMatch.click()
        XCTAssertTrue(sheet.waitUntilGone(Timeouts.dialog))
        XCTAssertTrue(waitFor(Timeouts.load) { self.total() != before }, "View as RLS_Test mà số liệu vẫn \(before)")
        modelingButton("View as").click()
        XCTAssertTrue(sheet.waitUntilExists(Timeouts.dialog))
        sheet.buttons["Stop viewing"].firstMatch.click()
        XCTAssertTrue(waitFor(Timeouts.load) { self.total() == before }, "Dừng xem mà số liệu không trở lại \(before)")
    }

    /// UI-MODEL-043 (NB-009): gõ bộ lọc có chuỗi trong nháy kép: chữ giữ nguyên, lưu được và lọc đúng.
    func testRoleFilterWithQuotedString() throws {
        try openNhom6()
        let before = total()
        XCTAssertNotEqual(before, "?")
        createRole(table: "Dim_CRM_Issue", expression: "Dim_CRM_Issue[product] = \"Credit card\"")
        modelingButton("View as").click()
        XCTAssertTrue(sheet.waitUntilExists(Timeouts.dialog), "Hộp View as không mở")
        let row = sheet.buttons.matching(NSPredicate(format: "label CONTAINS 'RLS_Test'")).firstMatch
        XCTAssertTrue(row.waitUntilExists(Timeouts.ui), "View as không liệt kê vai trò RLS_Test")
        reveal(row)
        row.click()
        sheet.buttons["Apply"].firstMatch.click()
        XCTAssertTrue(sheet.waitUntilGone(Timeouts.dialog))
        XCTAssertTrue(app.buttons["Stop viewing"].firstMatch.waitUntilExists(Timeouts.load), "Apply mà không vào chế độ xem theo vai trò")
        // NB-012: lọc vai trò trên bảng chiều làm mọi visual báo "TREATAS on the dense column … isn't supported yet". Khi sửa xong, bỏ XCTExpectFailure.
        XCTExpectFailure("NB-012: vai trò lọc bảng chiều làm visual báo lỗi TREATAS") {
            XCTAssertTrue(waitFor(Timeouts.ui) { self.total() == "9,328" }, "View as lọc Credit card mà \"Tổng khiếu nại\" là \(total()) (chờ 9,328)")
        }
    }

    /// UI-MODEL-041: Esc đóng Manage roles và View as (không lưu).
    func testEscClosesBothDialogs() throws {
        try openNhom6()
        modelingButton("Manage roles").click()
        XCTAssertTrue(sheet.waitUntilExists(Timeouts.dialog))
        app.typeKey(XCUIKeyboardKey.escape.rawValue, modifierFlags: [])
        XCTAssertTrue(sheet.waitUntilGone(Timeouts.dialog), "Esc không đóng Manage roles")
        modelingButton("View as").click()
        XCTAssertTrue(sheet.waitUntilExists(Timeouts.dialog))
        app.typeKey(XCUIKeyboardKey.escape.rawValue, modifierFlags: [])
        XCTAssertTrue(sheet.waitUntilGone(Timeouts.dialog), "Esc không đóng View as")
    }

    /// UI-MODEL-042: Enter chạy nút mặc định: Manage roles ▸ Save Roles (đóng), View as ▸ Apply (áp vai trò đang chọn).
    func testEnterRunsDefaultButtons() throws {
        try openNhom6()
        modelingButton("Manage roles").click()
        XCTAssertTrue(sheet.waitUntilExists(Timeouts.dialog))
        app.typeKey(XCUIKeyboardKey.return.rawValue, modifierFlags: [])
        XCTAssertTrue(sheet.waitUntilGone(Timeouts.load), "Enter không chạy Save Roles và đóng hộp")
        modelingButton("View as").click()
        XCTAssertTrue(sheet.waitUntilExists(Timeouts.dialog))
        let first = sheet.buttons.matching(NSPredicate(format: "label CONTAINS 'Vung'")).firstMatch
        XCTAssertTrue(first.waitUntilExists(Timeouts.ui), "View as không liệt kê vai trò có sẵn")
        first.click()
        app.typeKey(XCUIKeyboardKey.return.rawValue, modifierFlags: [])
        XCTAssertTrue(sheet.waitUntilGone(Timeouts.dialog), "Enter không chạy Apply và đóng hộp")
        modelingButton("View as").click()
        XCTAssertTrue(sheet.waitUntilExists(Timeouts.dialog))
        XCTAssertTrue(sheet.buttons["Stop viewing"].firstMatch.waitUntilExists(Timeouts.ui), "Enter không áp vai trò (không có nút Stop viewing)")
        app.typeKey(XCUIKeyboardKey.escape.rawValue, modifierFlags: [])
    }
}
