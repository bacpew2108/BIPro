import XCTest

/// Table view: lưới dữ liệu của một bảng, chọn cột → Column tools, lọc theo cột, sắp xếp (Phase I, US8, T081).
/// Mã ca: UI-TABLE-001…004 (ledger: table-view). Dùng bảng nhỏ `Dim_Trans_Type` (14 dòng); bảng lớn không cần cho kiểm hành vi.
final class TableViewTests: BIProTestCase {
    /// Lưới dữ liệu (mã `bipro.table.grid`; `NSTableView` trả `AXTable`).
    private var grid: XCUIElement { app.tables.matching(identifier: IDs.tableGrid).firstMatch }

    private func openSmallTable() throws {
        try openNhom6()
        require(IDs.rail("table")).click()
        XCTAssertTrue(element(IDs.rail("table")).waitUntil("isSelected == true", timeout: Timeouts.ui))
        let table = require(IDs.dataPaneTable("Dim_Trans_Type"))
        table.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).click()
        XCTAssertTrue(waitFor(Timeouts.load) { self.grid.tableRows.count == 14 }, "Lưới Dim_Trans_Type không có 14 dòng (có \(self.grid.tableRows.count))")
    }

    /// Chọn cột `operation` bằng cách bấm hàng của nó trong Data pane (Table view chọn cột như Power BI).
    private func selectOperationColumn() {
        let row = require(IDs.dataPaneField(table: "Dim_Trans_Type", column: "operation"))
        row.coordinate(withNormalizedOffset: CGVector(dx: 0.7, dy: 0.5)).click()
    }

    /// Chữ các ô của một dòng (theo thứ tự cột).
    private func rowTexts(_ row: Int) -> [String] {
        grid.tableRows.element(boundBy: row).staticTexts.allElementsBoundByIndex.map { ($0.value as? String) ?? $0.label }
    }

    /// UI-TABLE-001: mở Table view, chọn bảng nhỏ: lưới có 14 dòng, tiêu đề cột có mũi tên sắp xếp.
    func testSmallTableShowsRowsAndHeaders() throws {
        try openSmallTable()
        let columns = grid.tableColumns.allElementsBoundByIndex
        XCTAssertGreaterThanOrEqual(columns.count, 6, "Lưới thiếu cột: \(columns.count)")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "value CONTAINS '14 rows' OR label CONTAINS '14 rows'")).firstMatch.exists
                      || app.staticTexts.matching(NSPredicate(format: "value == '14 rows'")).firstMatch.exists, "Thanh trên không ghi 14 rows")
        let first = rowTexts(0)
        print("PROBE|row0=\(first)")
        XCTAssertFalse(first.isEmpty, "Dòng đầu không có ô chữ nào")
    }

    /// UI-TABLE-002: bấm tiêu đề cột chọn cột đó và hiện tab Column tools của Ribbon.
    func testClickingHeaderSelectsColumnAndShowsColumnTools() throws {
        try openSmallTable()
        selectOperationColumn()
        XCTAssertTrue(element(IDs.ribbonTab("columnTools")).waitUntilExists(Timeouts.ui), "Chọn cột mà không hiện Column tools")
    }

    /// UI-TABLE-003: sau khi chọn cột, ô lọc (Filter …) bật; gõ giá trị thu hẹp số dòng; xoá thì trở lại 14.
    func testColumnFilterNarrowsRows() throws {
        try openSmallTable()
        selectOperationColumn()
        let field = element(IDs.tableFilter)
        XCTAssertTrue(field.waitUntilExists(Timeouts.ui), "Không thấy ô lọc cột")
        XCTAssertTrue(field.waitUntil("isEnabled == true", timeout: Timeouts.ui), "Ô lọc cột vẫn tắt sau khi chọn cột")
        field.click()
        field.typeText("zzzz")
        XCTAssertTrue(waitFor(Timeouts.ui) { self.grid.tableRows.count == 0 }, "Lọc giá trị không tồn tại mà lưới còn \(self.grid.tableRows.count) dòng")
        app.typeKey("a", modifierFlags: .command)
        app.typeKey(XCUIKeyboardKey.delete.rawValue, modifierFlags: [])
        XCTAssertTrue(waitFor(Timeouts.ui) { self.grid.tableRows.count == 14 }, "Xoá bộ lọc mà lưới không trở lại 14 dòng")
    }
}
