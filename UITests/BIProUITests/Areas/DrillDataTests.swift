import XCTest

/// Data / Drill: Show data table (bảng dữ liệu của visual), bảng điểm dữ liệu sau khi chọn một ô, Esc đóng (Phase I, US8, T091).
/// Mã ca: UI-DRILL-001…003 (ledger: drill-down, ribbon visualTable/dataPointTable/expandNextLevel/drillUp/drillDown,
/// container drillActionsStackLeft/Right, dialog dataPointTable).
final class DrillDataTests: BIProTestCase {
    private func openDataDrillTab() {
        let tab = require(IDs.ribbonTab("dataDrill"))
        if !tab.isSelected { tab.click() }
    }

    /// UI-DRILL-001: chọn một biểu đồ, Data/Drill ▸ Show data table mở bảng dữ liệu của visual; Esc đóng.
    func testVisualTableOpensAndEscCloses() throws {
        try openNhom6()
        guard let chart = visual(labelPrefix: "Bar chart", timeout: Timeouts.ui) else { return XCTFail("Không thấy biểu đồ thanh") }
        chart.coordinate(withNormalizedOffset: CGVector(dx: 0.03, dy: 0.03)).click()
        openDataDrillTab()
        let show = require(IDs.ribbonCommand("visualTable"))
        XCTAssertTrue(show.waitUntil("isEnabled == true", timeout: Timeouts.ui), "Show data table vẫn vô hiệu khi đã chọn biểu đồ có dữ liệu")
        show.click()
        let sheet = app.sheets.firstMatch
        XCTAssertTrue(sheet.waitUntilExists(Timeouts.dialog), "Bảng dữ liệu của visual không mở")
        app.typeKey(XCUIKeyboardKey.escape.rawValue, modifierFlags: [])
        XCTAssertTrue(sheet.waitUntilGone(Timeouts.dialog), "Esc không đóng bảng dữ liệu của visual")
    }

    /// UI-DRILL-002: bấm một ô của treemap chọn điểm dữ liệu; Data/Drill ▸ Show data point table mở bảng điểm; Esc đóng.
    func testDataPointTableOpensAfterSelectingPoint() throws {
        try openNhom6()
        guard let tree = visual(labelPrefix: "Treemap", timeout: Timeouts.ui) else { return XCTFail("Không thấy treemap") }
        tree.coordinate(withNormalizedOffset: CGVector(dx: 0.25, dy: 0.4)).click()
        openDataDrillTab()
        let point = require(IDs.ribbonCommand("dataPointTable"))
        XCTAssertTrue(point.waitUntil("isEnabled == true", timeout: Timeouts.ui), "Show data point table vẫn vô hiệu sau khi chọn một điểm dữ liệu")
        point.click()
        let sheet = app.sheets.firstMatch
        XCTAssertTrue(sheet.waitUntilExists(Timeouts.dialog), "Bảng điểm dữ liệu không mở")
        app.typeKey(XCUIKeyboardKey.escape.rawValue, modifierFlags: [])
        XCTAssertTrue(sheet.waitUntilGone(Timeouts.dialog), "Esc không đóng bảng điểm dữ liệu")
    }

    /// UI-DRILL-003 (T114): không visual nào của Nhom6 dùng phân cấp nên tự dựng: trang trống, biểu đồ cột với phân cấp
    /// "Loại giao dịch" của `Dim_Trans_Type` ở trục danh mục và measure `Fact_Transaction[Trans Count]`. Expand next level xuống cấp 2
    /// (Drill up bật), Drill up về cấp 1 (Drill up tắt); Drill down là nút bật/tắt chế độ truy sâu.
    func testHierarchyDrillButtons() throws {
        try openNhom6()
        let addPage = app.buttons.matching(NSPredicate(format: "label == 'New page' AND NOT (identifier BEGINSWITH 'bipro.')")).firstMatch
        XCTAssertTrue(addPage.waitUntilExists(Timeouts.ui), "Không thấy nút + của thanh trang")
        addPage.click()
        require(IDs.visualGallery("clusteredColumnChart")).click()
        _ = require(IDs.canvasHandle("se"))
        require(IDs.dataPaneTable("Dim_Trans_Type")).coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).click()
        // Ô Category chỉ nhận một trường, Y chỉ nhận measure. Tích từng mục, chờ nó vào ô của visual
        // (`bipro.buildpane.field.<ô>.0`) rồi dừng ngay (bấm thêm sẽ bỏ tích).
        func tick(_ row: XCUIElement, into well: String, offsets: [Double]) {
            let added = element(IDs.buildField(well, 0))
            for offset in offsets where !added.exists {
                row.coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 0.5)).withOffset(CGVector(dx: offset, dy: 0)).click()
                _ = added.waitUntilExists(Timeouts.dialog)
            }
            XCTAssertTrue(added.exists, "Tích \(row.identifier) mà không vào ô \(well)")
        }
        tick(require(IDs.dataPaneHierarchy(table: "Dim_Trans_Type", name: "Loại giao dịch")), into: "category", offsets: [44, 40, 48])
        // Measure nằm trong thư mục hiển thị đang đóng: tìm theo tên thì bảng và thư mục tự mở; measure thụt vào nên ô tích xa hơn.
        let search = require(IDs.dataPaneSearch)
        search.coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 0.5)).withOffset(CGVector(dx: 60, dy: 0)).click()
        app.typeText("Trans Count")
        tick(require(IDs.dataPaneMeasure(table: "Fact_Transaction", name: "Trans Count")), into: "y", offsets: [60, 66, 54, 72])
        openDataDrillTab()
        let expand = require(IDs.ribbonCommand("expandNextLevel")), up = require(IDs.ribbonCommand("drillUp"))
        let down = require(IDs.ribbonCommand("drillDown"))
        XCTAssertTrue(expand.waitUntil("isEnabled == true", timeout: Timeouts.load), "Hai cột ở trục danh mục mà Expand next level vẫn tắt")
        XCTAssertFalse(up.isEnabled, "Đang ở cấp cao nhất mà Drill up đã bật")
        expand.click()
        XCTAssertTrue(up.waitUntil("isEnabled == true", timeout: Timeouts.ui), "Expand next level không xuống cấp 2 (Drill up vẫn tắt)")
        up.click()
        XCTAssertTrue(up.waitUntil("isEnabled == false", timeout: Timeouts.ui), "Drill up không về cấp 1")
        XCTAssertTrue(down.isEnabled, "Drill down tắt dù visual có cấp kế tiếp")
        let before = down.isSelected
        down.click()
        XCTAssertTrue(down.waitUntil("isSelected == \(!before)", timeout: Timeouts.ui), "Drill down không bật/tắt chế độ truy sâu")
        down.click()
        XCTAssertTrue(down.waitUntil("isSelected == \(before)", timeout: Timeouts.ui), "Bấm Drill down lần nữa không trả chế độ cũ")
        // Apply drill down filters to (Data/Drill và Format): ô chọn bật với visual có phân cấp, bấm mở menu, Esc đóng.
        for tabID in ["dataDrill", "format"] {
            let t = require(IDs.ribbonTab(tabID))
            if !t.isSelected { t.click() }
            // Mã của mục rơi vào nhãn tiêu đề: tìm nút menu theo nhãn trong vùng Ribbon.
            let menu = element(IDs.ribbonPanel).menuButtons.matching(NSPredicate(format: "label == 'Apply drill down filters to'")).firstMatch
            XCTAssertTrue(menu.waitUntilExists(Timeouts.ui), "\(tabID): không thấy nút menu Apply drill down filters to")
            menu.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).click()
            let entry = app.menuItems["Selected visual"].firstMatch
            XCTAssertTrue(entry.waitUntilExists(Timeouts.dialog), "\(tabID): Apply drill down filters to không mở menu")
            app.typeKey(XCUIKeyboardKey.escape.rawValue, modifierFlags: [])
            XCTAssertTrue(entry.waitUntilGone(Timeouts.dialog), "\(tabID): Esc không đóng menu Apply drill down filters to")
        }
    }
}
