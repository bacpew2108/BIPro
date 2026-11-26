import XCTest

/// Nút Ribbon của Table view chưa có ca sau đợt NB-004 (Phase I, T112): New measure/column/table ở các tab của Table view,
/// hàng định dạng nhanh `$ % , .00` khi chọn cột số.
/// Mã ca: UI-TABLE-020 (New measure/column/table), UI-TABLE-021 (định dạng nhanh)
/// (ledger: ribbon newMeasure/newColumn/newTable [table/*], currencyFormat, percentFormat, thousandsFormat, decimalFormat, container formattingQuickRow).
final class TableRibbonTests: BIProTestCase {
    /// Mở Nhom6, vào Table view, chọn bảng nhỏ Dim_Trans_Type (14 hàng).
    private func openTableView() throws {
        try openNhom6()
        require(IDs.rail("table")).click()
        XCTAssertTrue(element(IDs.rail("table")).waitUntil("isSelected == true", timeout: Timeouts.ui), "Không vào được Table view")
        require(IDs.dataPaneTable("Dim_Trans_Type")).coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).click()
    }

    private func tab(_ id: String) {
        let t = require(IDs.ribbonTab(id))
        if !t.isSelected { t.click() }      // bấm lại tab đang chọn sẽ thu gọn Ribbon
    }

    private func ribbonButton(_ id: String) -> XCUIElement {
        element(IDs.ribbonPanel).descendants(matching: .any).matching(identifier: IDs.ribbonCommand(id)).firstMatch
    }

    /// UI-TABLE-020: ở Table view, New measure / New column / New table của tab Home, Table tools và Column tools mở bản nháp
    /// trên thanh công thức (`Measure = `, `Column = `, `Table = `).
    func testNewCommandsOpenDraftInEveryTab() throws {
        try openTableView()
        let column = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH 'bipro.datapane.field.Dim_Trans_Type.'")).firstMatch
        let cases: [(tab: String, id: String, prefix: String)] = [
            ("home", "newMeasure", "Measure"), ("home", "newColumn", "Column"), ("home", "newTable", "Table"),
            ("tableTools", "newMeasure", "Measure"), ("tableTools", "newColumn", "Column"), ("tableTools", "newTable", "Table"),
            ("columnTools", "newColumn", "Column"),
        ]
        for item in cases {
            if item.tab == "columnTools" {
                // Tab Column tools chỉ hiện khi đang chọn một cột.
                XCTAssertTrue(column.waitUntilExists(Timeouts.ui), "Không thấy cột của Dim_Trans_Type")
                column.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).click()
            }
            tab(item.tab)
            let button = ribbonButton(item.id)
            XCTAssertTrue(button.waitUntil("isEnabled == true", timeout: Timeouts.ui), "\(item.tab)/\(item.id) không bật ở Table view")
            button.click()
            let editor = app.textViews.firstMatch
            XCTAssertTrue(waitFor(Timeouts.ui) { (editor.value as? String ?? "").hasPrefix(item.prefix) },
                          "\(item.tab)/\(item.id): thanh công thức không mở bản nháp \"\(item.prefix) = \" (đang là \(editor.value as? String ?? "không có"))")
        }
    }

    /// UI-TABLE-021: chọn cột số `trans_type_key`, tab Column tools: `$`, `%`, `,`, `.00` bật; bấm `$` thì nút `$` ở trạng thái
    /// chọn (định dạng tiền tệ), bấm `%` thì `%` được chọn thay; `,` và `.00` bật/tắt trạng thái chọn của chính nó.
    func testQuickFormatButtonsOnNumericColumn() throws {
        try openTableView()
        let key = require(IDs.dataPaneField(table: "Dim_Trans_Type", column: "trans_type_key"))
        key.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).click()
        tab("columnTools")
        let currency = ribbonButton("currencyFormat"), percent = ribbonButton("percentFormat")
        let thousands = ribbonButton("thousandsFormat"), decimals = ribbonButton("decimalFormat")
        for (name, button) in [("$", currency), ("%", percent), (",", thousands), (".00", decimals)] {
            XCTAssertTrue(button.waitUntil("isEnabled == true", timeout: Timeouts.ui), "Nút \(name) không bật khi chọn cột số")
        }
        currency.click()
        XCTAssertTrue(currency.waitUntil("isSelected == true", timeout: Timeouts.ui), "Bấm $ mà cột không sang định dạng tiền tệ")
        percent.click()
        XCTAssertTrue(percent.waitUntil("isSelected == true", timeout: Timeouts.ui), "Bấm % mà cột không sang định dạng phần trăm")
        XCTAssertTrue(currency.waitUntil("isSelected == false", timeout: Timeouts.ui), "Đã sang % mà $ vẫn được chọn")
        for (name, button) in [(",", thousands), (".00", decimals)] {
            let before = button.isSelected
            button.click()
            XCTAssertTrue(button.waitUntil("isSelected == \(!before)", timeout: Timeouts.ui), "Bấm \(name) không đổi trạng thái của chính nó")
        }
    }
}
