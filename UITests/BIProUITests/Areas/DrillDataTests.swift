import XCTest

/// Data / Drill: Show data table (bảng dữ liệu của visual), bảng điểm dữ liệu sau khi chọn một ô, Esc đóng (Phase I, US8, T091).
/// Mã ca: UI-DRILL-001…002 (ledger: drill-down, ribbon visualTable/dataPointTable, dialog dataPointTable).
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
}
