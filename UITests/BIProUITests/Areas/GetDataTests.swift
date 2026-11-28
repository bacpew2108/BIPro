import XCTest

/// Get Data: 5 connector tệp (CSV, Excel, JSON, SQLite, Parquet), hộp chọn tệp điền bằng ⇧⌘G (R12), Load đưa bảng vào Data pane;
/// Mã ca: UI-GETDATA-001 (CSV), UI-GETDATA-002 (Excel), UI-GETDATA-003 (JSON, NB-010), UI-GETDATA-004 (SQLite), UI-GETDATA-005 (Parquet),
/// UI-GETDATA-006 (Enter/Esc), UI-GETDATA-007 (tệp hỏng) (ledger: connector *, get-data, dialog getData). Phase I, US8, T086.
final class GetDataTests: BIProTestCase {
    private var sheet: XCUIElement { app.sheets.firstMatch }

    private func openGetData() {
        openBackstage()
        require(IDs.backstageItem("getdata")).click()
        XCTAssertTrue(sheet.waitUntilExists(Timeouts.dialog), "Hộp Get data không mở")
    }

    /// Hộp chọn tệp của hệ thống (R12): ⇧⌘G, đường dẫn thư mục, Enter, rồi chọn tên tệp.
    private func pickFile(_ url: URL) {
        XCTAssertTrue(waitFor(Timeouts.dialog) { self.app.dialogs.firstMatch.exists || self.app.sheets.count > 1 || self.app.windows.count > 1 }, "Hộp chọn tệp không hiện")
        app.typeKey("g", modifierFlags: [.command, .shift])
        _ = waitFor(Timeouts.quick) { false }
        app.typeText(url.path)
        app.typeKey(XCUIKeyboardKey.return.rawValue, modifierFlags: [])
        _ = waitFor(Timeouts.quick) { false }
        app.typeKey(XCUIKeyboardKey.return.rawValue, modifierFlags: [])   // Open
    }

    /// Mở blank report, đi hết luồng của một connector, bấm Load; trả về mã bảng đầu tiên vào Data pane (nếu có).
    private func load(kind: String, file: String, item: String? = nil) throws -> XCUIElement {
        let source = try Fixtures.sample(file, in: launcher.workDir)
        openBlankReport()
        openGetData()
        require(IDs.getDataConnector(kind)).click()
        app.buttons["Connect"].firstMatch.click()
        pickFile(source)
        let load = app.buttons["Load"].firstMatch
        XCTAssertTrue(load.waitUntilExists(Timeouts.load), "\(kind): không tới được bước Navigator (nút Load)")
        // Navigator nhiều bảng/trang tính: phải tích một mục thì Load mới bật.
        if let item {
            // Navigator nhiều bảng/trang tính: phải tích mục cần nạp thì Load mới bật. Không duyệt từng phần tử (bảng xem trước có
            // hàng trăm ô, mỗi lần đọc vài giây): chọn theo tên rồi bấm ô tích nằm bên trái nhãn (thử lần lượt các khoảng lệch sang trái cho tới khi Load bật).
            let label = app.staticTexts.matching(NSPredicate(format: "value == %@ OR label == %@", item, item)).firstMatch
            XCTAssertTrue(label.waitUntilExists(Timeouts.ui), "\(kind): không thấy mục \(item) trong Navigator")
            for offset in [-35.0, -39.0, -43.0, -47.0, -31.0, -51.0] where !(load.isEnabled) {
                print("PROBE|\(kind) thử lệch \(offset)")
                label.coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 0.5)).withOffset(CGVector(dx: offset, dy: 0)).click()
                _ = load.waitUntil("isEnabled == true", timeout: Timeouts.quick)
            }
            XCTAssertTrue(load.isEnabled, "\(kind): đã tích \(item) mà Load vẫn tắt")
        }
        load.click()
        XCTAssertTrue(app.buttons["Load"].firstMatch.waitUntilGone(Timeouts.load), "\(kind): Load không đóng hộp")
        let table = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'bipro.datapane.table.'")).firstMatch
        XCTAssertTrue(table.waitUntilExists(Timeouts.load), "\(kind): Data pane không có bảng sau khi Load")
        return table
    }

    /// Vào Table view, chọn bảng vừa nạp và đọc số dòng ở thanh trên ("10.000 rows" hoặc "10,000 rows" tuỳ vùng).
    private func rowCount(table: XCUIElement) -> Int? {
        require(IDs.rail("table")).click()
        XCTAssertTrue(element(IDs.rail("table")).waitUntil("isSelected == true", timeout: Timeouts.ui))
        require(table.identifier).coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).click()
        let label = app.staticTexts.matching(NSPredicate(format: "value ENDSWITH ' rows' OR label ENDSWITH ' rows'")).firstMatch
        guard label.waitUntilExists(Timeouts.load) else { return nil }
        let text = (label.value as? String) ?? label.label
        return Int(text.filter(\.isNumber))
    }

    private func assertRows(_ expected: Int?, table: XCUIElement, kind: String) {
        let rows = rowCount(table: table)
        print("PROBE|\(kind) rows=\(String(describing: rows))")
        if let expected { XCTAssertEqual(rows, expected, "\(kind): số dòng nạp vào") } else { XCTAssertGreaterThan(rows ?? 0, 0, "\(kind): bảng nạp vào rỗng") }
    }

    func testCSV() throws { assertRows(10_000, table: try load(kind: "csv", file: "sales_2026.csv"), kind: "csv") }
    /// Navigator Excel: Customers (50), Notes (3), Sales (500), bảng tên SalesTable (500): tích Sales.
    func testExcel() throws { assertRows(500, table: try load(kind: "excel", file: "sales_2026.xlsx", item: "Sales"), kind: "excel") }
    /// UI-GETDATA-003: JSON mở thẳng Power Query. Mở rộng danh sách trong 100 đơn tạo 203 dòng sau Close & Apply.
    func testJSON() throws {
        let source = try Fixtures.sample("orders.json", in: launcher.workDir)
        openBlankReport()
        openGetData()
        require(IDs.getDataConnector("json")).click()
        app.buttons["Connect"].firstMatch.click()
        pickFile(source)
        let closeAndApply = app.buttons["Close & Apply"].firstMatch
        XCTAssertTrue(closeAndApply.waitUntilExists(Timeouts.load), "JSON không mở Power Query Editor")
        closeAndApply.click()
        XCTAssertTrue(closeAndApply.waitUntilGone(Timeouts.load), "Close & Apply không đóng Power Query Editor")
        let table = require(IDs.dataPaneTable("orders"), timeout: Timeouts.load)
        XCTAssertEqual(tableRowCount(table), 203, "JSON: số dòng sau khi mở rộng danh sách")
    }
    /// Navigator SQLite liệt kê NorthSales (view), Customers (50), Sales (1.000): tích Sales.
    func testSQLite() throws { assertRows(1_000, table: try load(kind: "sqlite", file: "sales_2026.sqlite", item: "Sales"), kind: "sqlite") }
    func testParquet() throws { assertRows(10_000, table: try load(kind: "parquet", file: "sales_2026.parquet"), kind: "parquet") }

    /// UI-GETDATA-008 (NB-013): gõ dấu nháy đơn và kép trong ô SQL ở bước địa chỉ PostgreSQL.
    func testPostgresStatementKeepsStraightQuotes() {
        openBlankReport()
        openGetData()
        require(IDs.getDataConnector("postgres")).click()
        app.buttons["Connect"].firstMatch.click()
        let advanced = sheet.buttons["Advanced options"].firstMatch
        XCTAssertTrue(advanced.waitUntilExists(Timeouts.dialog), "Không thấy tuỳ chọn nâng cao PostgreSQL")
        advanced.click()
        let editor = sheet.textViews.firstMatch
        XCTAssertTrue(editor.waitUntilExists(Timeouts.dialog))
        editor.click()
        let sql = #"SELECT 'North' AS "region""#
        editor.typeText(sql)
        XCTAssertEqual(editor.value as? String, sql)
    }

    /// UI-GETDATA-007: tệp sai định dạng (đuôi .xlsx nhưng không phải zip) báo "Unable to open data source",
    /// không tới Navigator; huỷ hộp thì bảng đã nạp trước đó còn nguyên 100 dòng.
    func testCorruptFileShowsErrorAndKeepsData() throws {
        let (_, table) = try loadFileSource(kind: "csv", file: "sales_100.csv")
        let corrupt = launcher.workDir.appendingPathComponent("corrupt.xlsx")
        try Data("đây không phải tệp Excel".utf8).write(to: corrupt)
        openGetData()
        require(IDs.getDataConnector("excel")).click()
        app.buttons["Connect"].firstMatch.click()
        pickFile(corrupt)
        let message = app.staticTexts.matching(NSPredicate(format: "value == 'Unable to open data source' OR label == 'Unable to open data source'")).firstMatch
        XCTAssertTrue(message.waitUntilExists(Timeouts.load), "Tệp hỏng mà không báo lỗi")
        XCTAssertFalse(app.buttons["Load"].firstMatch.isEnabled && app.buttons["Load"].firstMatch.exists, "Tệp hỏng mà vẫn cho Load")
        app.typeKey(XCUIKeyboardKey.escape.rawValue, modifierFlags: [])
        XCTAssertTrue(message.waitUntilGone(Timeouts.dialog), "Esc không đóng hộp báo lỗi")
        XCTAssertEqual(tableRowCount(table), 100, "Sau khi mở tệp hỏng, bảng đã nạp bị đổi")
    }

    /// UI-GETDATA-006: Enter ở hộp Get data chạy nút mặc định "Connect": mở hộp chọn tệp; Esc ở hộp chọn tệp huỷ, hộp Get data còn.
    func testEnterConnectsAndOpenPanelEscCancels() throws {
        openBlankReport()
        openGetData()
        require(IDs.getDataConnector("csv")).click()
        app.typeKey(XCUIKeyboardKey.return.rawValue, modifierFlags: [])
        XCTAssertTrue(waitFor(Timeouts.dialog) { self.app.dialogs.firstMatch.exists || self.app.sheets.count > 1 || self.app.windows.count > 1 },
                      "Enter không chạy Connect (hộp chọn tệp không mở)")
        app.typeKey(XCUIKeyboardKey.escape.rawValue, modifierFlags: [])
        XCTAssertTrue(waitFor(Timeouts.dialog) { !self.app.dialogs.firstMatch.exists && self.app.windows.count == 1 }, "Esc không đóng hộp chọn tệp")
        XCTAssertTrue(element(IDs.getDataConnector("csv")).exists, "Hộp Get data đã mất sau khi huỷ hộp chọn tệp")
    }
}
