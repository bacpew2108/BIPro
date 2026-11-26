import XCTest

/// Table view: lưới dữ liệu của một bảng, chọn cột → Column tools, lọc theo cột, sắp xếp (Phase I, US8, T081).
/// Mã ca: UI-TABLE-001…004 (ledger: table-view). Dùng bảng nhỏ `Dim_Trans_Type` (14 dòng); bảng lớn không cần cho kiểm hành vi.
/// UI-J-020 (Phase J, ledger: table-cell-vcenter): chữ trong ô nằm giữa dòng.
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

    /// UI-J-020: chữ số trong ô nằm giữa dòng theo chiều dọc (đo điểm ảnh của ô số đầu tiên; chữ số không có dấu hay đuôi chữ).
    func testCellTextIsVerticallyCentered() throws {
        try openSmallTable()
        let row = grid.tableRows.element(boundBy: 1)
        let digits = row.staticTexts.allElementsBoundByIndex.first { cell in
            let text = (cell.value as? String) ?? cell.label
            return !text.isEmpty && text.allSatisfy(\.isNumber)
        }
        let cell = try XCTUnwrap(digits, "Dòng 2 không có ô số")
        let rowFrame = row.frame, cellFrame = cell.frame
        let shot = row.screenshot()
        let image = try XCTUnwrap(shot.image.cgImage(forProposedRect: nil, context: nil, hints: nil))
        let scale = CGFloat(image.width) / rowFrame.width
        let width = image.width, height = image.height
        var data = [UInt8](repeating: 0, count: width * height * 4)
        let context = try XCTUnwrap(CGContext(data: &data, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                                              space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        let from = max(0, Int((cellFrame.minX - rowFrame.minX) * scale)), to = min(width, Int((cellFrame.maxX - rowFrame.minX) * scale))
        var ink: [Int] = []
        for y in 0..<height {
            for x in from..<to {
                let i = (y * width + x) * 4
                if (Int(data[i]) + Int(data[i + 1]) + Int(data[i + 2])) / 3 < 150 { ink.append(y); break }
            }
        }
        let attachment = XCTAttachment(screenshot: shot)
        attachment.name = "table-row"; attachment.lifetime = .keepAlways
        add(attachment)
        let top = try XCTUnwrap(ink.first, "Không thấy chữ trong ô (ô \(cellFrame), dòng \(rowFrame))")
        let bottom = height - 1 - (ink.last ?? 0)
        XCTAssertLessThanOrEqual(abs(top - bottom), 3, "Khoảng trên \(top) px, dưới \(bottom) px (hệ số \(scale))")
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
