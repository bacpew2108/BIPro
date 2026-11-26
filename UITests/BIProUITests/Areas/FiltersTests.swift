import XCTest

/// Filters pane: thêm bộ lọc trang bằng menu cột, thẻ hiện, mở thẻ chọn giá trị làm đổi số liệu, bỏ bộ lọc (Phase I, US8, T091).
/// Mã ca: UI-FILTER-001…002, UI-FILTER-003 (Advanced chữ), UI-FILTER-004 (Advanced ngày) (ledger: filters-pane).
final class FiltersTests: BIProTestCase {
    /// Nút × nằm trong nhãn của nút đầu thẻ nên cây trợ năng gộp lại: bấm theo toạ độ ở mép phải thẻ.
    private func removeCard(_ title: String) {
        let card = require(IDs.filterCard(title))
        let frame = card.frame
        let origin = card.coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 0))
        origin.withOffset(CGVector(dx: frame.width - 14, dy: 14)).click()
    }

    private func addPageFilter(table: String, column: String) {
        // Filters pane thu gọn sẵn: bấm biểu tượng bên trái để mở.
        if !element(IDs.filterAdd("page")).exists {
            let expand = app.buttons["Expand Filters pane"].firstMatch
            XCTAssertTrue(expand.waitUntilExists(Timeouts.ui), "Không thấy nút mở Filters pane")
            expand.click()
        }
        let add = require(IDs.filterAdd("page"))
        add.click()
        let tableItem = app.menuItems[table].firstMatch
        XCTAssertTrue(tableItem.waitUntilExists(Timeouts.dialog), "Không thấy bảng \(table) trong menu thêm bộ lọc")
        tableItem.click()
        let columnItem = app.menuItems[column].firstMatch
        XCTAssertTrue(columnItem.waitUntilExists(Timeouts.dialog), "Không thấy cột \(column) trong menu thêm bộ lọc")
        columnItem.click()
    }

    /// UI-FILTER-001: thêm bộ lọc trang `Dim_CRM_Issue.product` bằng menu: thẻ hiện; nút × bỏ thẻ.
    func testAddAndRemovePageFilter() throws {
        try openNhom6()
        addPageFilter(table: "Dim_CRM_Issue", column: "product")
        _ = require(IDs.filterCard("product"))
        removeCard("product")
        XCTAssertTrue(element(IDs.filterCard("product")).waitUntilGone(Timeouts.ui), "Bấm × mà thẻ bộ lọc vẫn còn")
    }

    /// UI-FILTER-002: mở thẻ, chọn một giá trị làm đổi thẻ KPI "Tổng khiếu nại"; bỏ thẻ thì số trở lại.
    func testPageFilterChangesKPI() throws {
        try openNhom6()
        func total() -> String {
            guard let card = visual(labelPrefix: "Card: Tổng khiếu nại", timeout: Timeouts.ui) else { return "?" }
            return card.descendants(matching: .staticText).allElementsBoundByIndex
                .map { $0.label.isEmpty ? ($0.value as? String ?? "") : $0.label }.first(where: { !$0.isEmpty }) ?? "?"
        }
        let before = total()
        XCTAssertNotEqual(before, "?", "Không đọc được thẻ KPI")
        addPageFilter(table: "Dim_CRM_Issue", column: "product")
        require(IDs.filterCard("product")).click()
        // Giá trị "Credit card" trong danh sách chọn của thẻ là một **nút**. Không tìm theo chữ tĩnh: canvas cũng có chữ
        // "Credit card" (bấm vào đó là lọc chéo, không phải bộ lọc của thẻ — nguyên nhân báo nhầm NB-006).
        let option = app.buttons["Credit card"].firstMatch
        XCTAssertTrue(option.waitUntilExists(Timeouts.ui), "Thẻ bộ lọc không có giá trị Credit card")
        // Bấm theo toạ độ của nút: XCUITest không tính được điểm bấm trong danh sách cuộn thấp của thẻ.
        func clickOption() { option.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).click() }
        clickOption()
        XCTAssertTrue(waitFor(Timeouts.ui) { total() != before }, "Lọc Credit card mà \"Tổng khiếu nại\" vẫn là \(before)")
        // Chưa lọc thì mọi giá trị đều đang đánh dấu: bấm "Credit card" bỏ đánh dấu nó, thẻ ghi giá trị còn lại.
        XCTAssertTrue(require(IDs.filterCard("product")).label.contains("is Bank account or service"),
                      "Thẻ bộ lọc không ghi \"is Bank account or service\": \(require(IDs.filterCard("product")).label)")
        // Bỏ chọn giá trị thì số liệu trở lại (bộ lọc áp đúng).
        clickOption()
        XCTAssertTrue(waitFor(Timeouts.ui) { total() == before }, "Bỏ chọn Credit card mà số liệu không trở lại \(before)")
        clickOption()
        XCTAssertTrue(waitFor(Timeouts.ui) { total() != before })
        removeCard("product")
        XCTAssertTrue(element(IDs.filterCard("product")).waitUntilGone(Timeouts.ui), "Bấm × mà thẻ bộ lọc đang mở vẫn còn")
        XCTAssertTrue(waitFor(Timeouts.ui) { total() == before }, "Bỏ thẻ bộ lọc mà số liệu không trở lại \(before)")
    }

    /// Số trên thẻ KPI "Tổng khiếu nại" của trang D3.
    private func kpiTotal() -> String {
        guard let card = visual(labelPrefix: "Card: Tổng khiếu nại", timeout: Timeouts.ui) else { return "?" }
        return card.descendants(matching: .staticText).allElementsBoundByIndex
            .map { $0.label.isEmpty ? ($0.value as? String ?? "") : $0.label }.first(where: { !$0.isEmpty }) ?? "?"
    }

    /// Mở menu thả của thẻ bộ lọc (nhãn đang hiện một trong `current`, ngăn bằng `|`) rồi chọn `item`. Menu lộ ra là
    /// menuButton, popUpButton hoặc chỉ chữ của nhãn: thử lần lượt.
    private func pick(_ current: String, _ item: String) {
        let labels = current.split(separator: "|").map(String.init)
        let match = NSPredicate(format: "label IN %@ OR title IN %@ OR value IN %@", labels, labels, labels)
        let candidates = [app.menuButtons.matching(match).firstMatch, app.popUpButtons.matching(match).firstMatch,
                          app.staticTexts.matching(match).firstMatch]
        XCTAssertTrue(waitFor(Timeouts.ui) { candidates.contains { $0.exists } }, "Không thấy ô chọn đang ghi \(current)")
        guard let label = candidates.first(where: { $0.exists }) else { return }
        label.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).click()   // menu trong thẻ cuộn: XCUITest báo "not hittable"
        let entry = app.menuItems[item].firstMatch
        XCTAssertTrue(entry.waitUntilExists(Timeouts.ui), "Menu \(current) không có mục \(item)")
        entry.click()
    }

    /// Bật Advanced filtering trên thẻ `column`, đổi kiểu điều kiện đầu thành `kind` (nil = giữ mặc định: "contains" với chữ,
    /// "is after" với ngày), nhập `operand`, Enter áp dụng.
    private func applyAdvanced(table: String, column: String, kind: String?, operand: String, placeholder: String) {
        addPageFilter(table: table, column: column)
        require(IDs.filterCard(column)).click()
        pick("Basic filtering", "Advanced filtering")
        if let kind { pick("is|contains", kind) }
        let field = app.textFields.matching(NSPredicate(format: "placeholderValue == %@", placeholder)).firstMatch
        XCTAssertTrue(field.waitUntilExists(Timeouts.ui), "Không thấy ô nhập giá trị của Advanced filtering")
        field.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).click()   // thẻ cuộn: XCUITest báo "not hittable"
        app.typeText(operand)
        app.typeKey(XCUIKeyboardKey.return.rawValue, modifierFlags: [])
    }

    /// UI-FILTER-003: Advanced filtering "contains card" trên product đổi KPI; "Clear filter" trả số cũ.
    func testAdvancedTextFilter() throws {
        try openNhom6()
        let before = kpiTotal()
        XCTAssertNotEqual(before, "?", "Không đọc được thẻ KPI")
        applyAdvanced(table: "Dim_CRM_Issue", column: "product", kind: nil, operand: "card", placeholder: "Enter value")
        XCTAssertTrue(waitFor(Timeouts.ui) { self.kpiTotal() != before }, "Advanced \"contains card\" mà KPI vẫn là \(before)")
        app.buttons["Clear filter"].firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).click()
        XCTAssertTrue(waitFor(Timeouts.ui) { self.kpiTotal() == before }, "Clear filter mà KPI không trở lại \(before)")
    }

    /// UI-FILTER-004: lọc ngày Dim_Date[full_date] "is after 2099-01-01" (kiểu mặc định của cột ngày; sau mọi dữ liệu) đổi KPI; "Clear filter" trả số cũ.
    func testAdvancedDateFilter() throws {
        try openNhom6()
        let before = kpiTotal()
        XCTAssertNotEqual(before, "?", "Không đọc được thẻ KPI")
        applyAdvanced(table: "Dim_Date", column: "full_date", kind: nil, operand: "2099-01-01", placeholder: "YYYY-MM-DD")
        XCTAssertTrue(waitFor(Timeouts.ui) { self.kpiTotal() != before }, "Lọc ngày từ 2099 mà KPI vẫn là \(before)")
        app.buttons["Clear filter"].firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).click()
        XCTAssertTrue(waitFor(Timeouts.ui) { self.kpiTotal() == before }, "Clear filter mà KPI không trở lại \(before)")
    }
}
