import XCTest

/// Format pane và Analytics pane của Visualizations (Phase I, US8, T090). Mã ca: UI-FMT-001…003
/// (ledger: format-pane, analytics-pane, visual-selection-format).
final class FormatAnalyticsTests: BIProTestCase {
    private func select(_ labelPrefix: String) throws {
        try openNhom6()
        guard let target = visual(labelPrefix: labelPrefix, timeout: Timeouts.ui) else { return XCTFail("Không thấy visual \(labelPrefix)") }
        target.coordinate(withNormalizedOffset: CGVector(dx: 0.03, dy: 0.03)).click()
    }

    /// Phần tử bất kỳ có nhãn/giá trị/tiêu đề chứa `text` (SwiftUI đặt chữ vào `label` hay `value` tuỳ loại phần tử).
    private func anyText(_ text: String, exact: Bool = false) -> XCUIElement {
        let op = exact ? "==" : "CONTAINS"
        let predicate = NSPredicate(format: "label \(op) %@ OR value \(op) %@ OR title \(op) %@", text, text, text)
        let fast = app.staticTexts.matching(predicate).firstMatch
        return fast.exists ? fast : app.buttons.matching(predicate).firstMatch
    }

    private func openPaneTab(_ label: String) {
        let tab = app.buttons[label].firstMatch
        XCTAssertTrue(tab.waitUntilExists(Timeouts.ui), "Không thấy tab \(label) của Visualizations pane")
        tab.click()
    }

    /// UI-FMT-001: chọn biểu đồ thanh hiện Format pane; ô tìm lọc các thẻ (Legend có, từ vô nghĩa không còn thẻ nào), xoá thì thẻ trở lại.
    func testFormatSearchFiltersCards() throws {
        try select("Bar chart")
        openPaneTab("Format your visual")
        let search = require(IDs.formatSearch)
        XCTAssertTrue(element(IDs.formatCard("legend")).waitUntilExists(Timeouts.ui), "Biểu đồ thanh không có thẻ Legend trước khi tìm")
        search.click()
        search.typeText("zzzqq")
        XCTAssertTrue(anyText("No cards match").waitUntilExists(Timeouts.ui), "Từ khoá vô nghĩa mà Format pane không báo \"No cards match\"")
        XCTAssertFalse(element(IDs.formatCard("legend")).exists, "Từ khoá vô nghĩa mà thẻ Legend vẫn hiện")
        app.typeKey("a", modifierFlags: .command)
        search.typeText("Legend")
        XCTAssertTrue(element(IDs.formatCard("legend")).waitUntilExists(Timeouts.ui), "Tìm \"Legend\" mà không thấy thẻ Legend")
    }

    /// UI-FMT-002: bấm đầu thẻ Legend mở rộng các thuộc tính; bấm lần nữa thu lại.
    func testFormatCardExpands() throws {
        try select("Bar chart")
        openPaneTab("Format your visual")
        let card = require(IDs.formatCard("legend"))
        let collapsed = app.descendants(matching: .any).count
        card.click()
        XCTAssertTrue(waitFor(Timeouts.ui) { self.app.descendants(matching: .any).count > collapsed }, "Bấm thẻ Legend mà không mở rộng thêm thuộc tính")
        let expanded = app.descendants(matching: .any).count
        card.click()
        XCTAssertTrue(waitFor(Timeouts.ui) { self.app.descendants(matching: .any).count < expanded }, "Bấm lần nữa mà thẻ Legend không thu lại")
    }

    /// UI-FMT-003: Analytics: chọn biểu đồ cột/thanh, thêm đường hằng số Y (100) thấy dòng "…: 100" và gỡ bằng ⌘Z.
    func testAnalyticsConstantLine() throws {
        try select("Bar chart")
        openPaneTab("Add further analyses to your visual")
        let valueField = app.textFields["Y value"].firstMatch
        XCTAssertTrue(valueField.waitUntilExists(Timeouts.ui), "Không thấy ô Y value của Analytics pane")
        valueField.click()
        app.typeKey("a", modifierFlags: .command)
        valueField.typeText("123")
        app.buttons["+ Add"].firstMatch.click()
        let line = app.staticTexts.matching(NSPredicate(format: "value ENDSWITH ': 123'")).firstMatch
        XCTAssertTrue(line.waitUntilExists(Timeouts.ui), "Thêm đường hằng số mà không thấy dòng \": 123\"")
        require(IDs.titlebarUndo).click()      // ⌘Z khi tiêu điểm còn ở ô nhập chỉ hoàn tác chữ gõ, nên bấm nút Undo
        XCTAssertTrue(line.waitUntilGone(Timeouts.ui), "Undo không gỡ đường hằng số")
    }
}
