import XCTest

/// Filters pane: thêm bộ lọc trang bằng menu cột, thẻ hiện, mở thẻ chọn giá trị làm đổi số liệu, bỏ bộ lọc (Phase I, US8, T091).
/// Mã ca: UI-FILTER-001…002 (ledger: filters-pane).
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
        // Giá trị "Credit card" trong danh sách chọn của thẻ (chữ tĩnh; không dùng `value` trên `.any`: giá trị số làm vị từ CONTAINS ném ngoại lệ).
        let option = app.staticTexts.matching(NSPredicate(format: "label == 'Credit card' OR value == 'Credit card'")).firstMatch
        XCTAssertTrue(option.waitUntilExists(Timeouts.ui), "Thẻ bộ lọc không có giá trị Credit card")
        option.click()
        XCTAssertTrue(waitFor(Timeouts.ui) { total() != before }, "Lọc Credit card mà \"Tổng khiếu nại\" vẫn là \(before)")
        // Bỏ chọn giá trị thì số liệu trở lại (bộ lọc áp đúng).
        option.click()
        XCTAssertTrue(waitFor(Timeouts.ui) { total() == before }, "Bỏ chọn Credit card mà số liệu không trở lại \(before)")
        option.click()
        XCTAssertTrue(waitFor(Timeouts.ui) { total() != before })
        removeCard("product")
        XCTAssertTrue(element(IDs.filterCard("product")).waitUntilGone(Timeouts.ui), "Bấm × mà thẻ bộ lọc đang mở vẫn còn")
        // NB-006: thẻ đã biến mất nhưng bộ lọc vẫn áp lên visual (đã đo: 9,328 thay vì 23,419). Khi sửa xong, bỏ XCTExpectFailure.
        XCTExpectFailure("NB-006: bỏ thẻ bộ lọc không bỏ tác dụng của nó lên visual") {
            XCTAssertTrue(waitFor(Timeouts.ui) { total() == before }, "Bỏ thẻ bộ lọc mà số liệu không trở lại \(before)")
        }
    }
}
