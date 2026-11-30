import XCTest

/// Kiểm thử giao diện XCUITest trên BI Pro.app thật cho:
/// - Toàn bộ 12 visual mới/mở khoá theo REA Power BI Desktop 2.160.1151.0 (Gantt, Azure Map, Q&A, Scorecard, Heat Map, Key Influencers, Decomposition Tree, Smart Narrative, Python/R Script, ArcGIS, RDL).
/// - Phase N Format Pane (Conditional Formatting cho Chart, Report Page Tooltips tab General, thẻ định dạng Gantt/AzureMap/HeatMap).
/// - Phase M Enterprise Connectors trong hộp thoại Get Data (Web, MySQL, SQL Server).
final class AllVisualsREAUITests: BIProTestCase {
    private func openPaneTab(_ label: String) {
        let tab = app.buttons[label].firstMatch
        XCTAssertTrue(tab.waitUntilExists(Timeouts.ui), "Không thấy tab \(label) của Visualizations pane")
        tab.click()
    }

    private func deleteSelectedVisual(expectedCount: Int) {
        app.typeKey(XCUIKeyboardKey.delete.rawValue, modifierFlags: [])
        if !waitFor(Timeouts.quick, { self.canvasVisualCount() == expectedCount }) {
            let last = app.descendants(matching: .any)
                .matching(NSPredicate(format: "identifier BEGINSWITH 'bipro.canvas.visual.'"))
                .allElementsBoundByIndex.last
            last?.coordinate(withNormalizedOffset: CGVector(dx: 0.04, dy: 0.04)).click()
            app.typeKey(XCUIKeyboardKey.delete.rawValue, modifierFlags: [])
        }
        XCTAssertTrue(waitFor(Timeouts.ui) { self.canvasVisualCount() == expectedCount },
                      "⌫ không xoá visual (kỳ vọng \(expectedCount), thực tế \(canvasVisualCount()))")
    }

    /// 1. Bấm trực tiếp từng ô trong 12 ô visual mới / vừa mở khoá trên Visualizations gallery:
    ///    xác nhận nút bật, chèn thành công lên canvas, xoá bằng ⌫ và hoàn tác bằng ⌘Z.
    func testGalleryInsertsAll12NewREAVisualsAndUndoes() {
        openBlankReport()
        let newSlots = [
            "azureMap", "rScript", "pythonScript",
            "keyInfluencers", "decompositionTree", "qa",
            "smartNarrative", "paginatedReport", "arcGIS",
            "ganttChart", "scorecard", "heatMap",
        ]
        for slotID in newSlots {
            let before = canvasVisualCount()
            let slot = element(IDs.visualGallery(slotID))
            XCTAssertTrue(slot.waitUntilExists(Timeouts.ui), "Không thấy ô gallery \(slotID)")
            XCTAssertTrue(slot.isEnabled, "Ô gallery \(slotID) đáng lẽ phải bật nhưng vẫn vô hiệu")
            slot.click()
            XCTAssertTrue(waitFor(Timeouts.ui) { self.canvasVisualCount() == before + 1 },
                          "Bấm ô \(slotID) không chèn visual lên canvas")
            XCTAssertEqual(app.state, .runningForeground, "Chèn \(slotID) làm app thoát bất thường")

            // Xoá bằng ⌫ rồi hoàn tác bằng ⌘Z, sau đó xoá sạch trước vòng tiếp theo
            deleteSelectedVisual(expectedCount: before)
            app.typeKey("z", modifierFlags: .command)
            XCTAssertTrue(waitFor(Timeouts.ui) { self.canvasVisualCount() == before + 1 },
                          "⌘Z không khôi phục visual \(slotID)")
            deleteSelectedVisual(expectedCount: before)
        }
    }

    /// 2. Kiểm tra ô Build well & thẻ Format Pane cho Gantt Chart, Azure Map và Heat Map trên báo cáo Nhom6.
    func testGanttAzureMapHeatMapBuildWellsAndFormatCards() throws {
        try openNhom6()
        // Thêm một trang trống trên Nhom6 để tránh chọn nhầm Textbox tiêu đề có sẵn ở D3
        let newPageBtn = app.buttons["New page"].firstMatch
        XCTAssertTrue(newPageBtn.waitUntilExists(Timeouts.ui), "Không thấy nút New page trên thanh tab trang")
        newPageBtn.click()
        XCTAssertTrue(waitFor(Timeouts.ui) { self.canvasVisualCount() == 0 }, "Trang mới trên Nhom6 phải trống")

        let checks: [(slotID: String, well: String)] = [
            ("ganttChart", "task"),
            ("azureMap", "category"),
            ("heatMap", "category"),
        ]
        for check in checks {
            let before = canvasVisualCount()
            let slot = require(IDs.visualGallery(check.slotID))
            slot.click()
            XCTAssertTrue(waitFor(Timeouts.ui) { self.canvasVisualCount() == before + 1 },
                          "Không chèn được \(check.slotID) trên Nhom6")

            // Kiểm tra ô Build well xuất hiện
            XCTAssertTrue(element(IDs.buildWell(check.well)).waitUntilExists(Timeouts.ui),
                          "\(check.slotID) thiếu ô Build well '\(check.well)'")

            // Chuyển sang Format pane kiểm tra ô tìm kiếm & quay lại Build
            openPaneTab("Format your visual")
            XCTAssertTrue(element(IDs.formatSearch).waitUntilExists(Timeouts.ui),
                          "Format pane không hiện ô tìm kiếm khi chọn \(check.slotID)")
            openPaneTab("Build visual")

            deleteSelectedVisual(expectedCount: before)
        }
    }

    /// 3. Phase N: Conditional Formatting cho Clustered Column Chart + Report Page Tooltip card trên tab General.
    func testChartConditionalFormattingAndReportPageTooltipCard() {
        openBlankReport()
        let before = canvasVisualCount()
        require(IDs.visualGallery("clusteredColumnChart")).click()
        XCTAssertTrue(waitFor(Timeouts.ui) { self.canvasVisualCount() == before + 1 })

        openPaneTab("Format your visual")

        // Nút Conditional formatting… phải xuất hiện trên biểu đồ cột
        let cfBtn = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Conditional formatting'")).firstMatch
        XCTAssertTrue(cfBtn.waitUntilExists(Timeouts.ui), "Không thấy nút Conditional formatting… trên Clustered Column Chart")
        XCTAssertTrue(cfBtn.isEnabled)
        cfBtn.click()
        XCTAssertTrue(app.sheets.firstMatch.waitUntilExists(Timeouts.dialog), "Bấm Conditional formatting… không mở sheet")
        app.typeKey(XCUIKeyboardKey.escape.rawValue, modifierFlags: [])
        XCTAssertTrue(app.sheets.firstMatch.waitUntilGone(Timeouts.dialog), "Esc không đóng sheet Conditional formatting")

        // Chuyển sang tab General -> xác nhận có thẻ Tooltips (Report Page Tooltip)
        let generalTab = app.buttons["General"].firstMatch
        XCTAssertTrue(generalTab.waitUntilExists(Timeouts.ui), "Không thấy tab General trong Format pane")
        generalTab.click()
        let tooltipsBtn = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Tooltips'")).firstMatch
        XCTAssertTrue(tooltipsBtn.waitUntilExists(Timeouts.ui), "Không thấy thẻ Tooltips (Report Page Tooltip) trên tab General")
    }

    /// 4. Phase M: Kiểm tra 3 Enterprise Connectors (Web, MySQL, SQL Server) hiện trong menu & hộp thoại Get data.
    func testEnterpriseConnectorsAppearInGetDataDialog() {
        openBlankReport()
        require(IDs.ribbonCommand("getData")).click()
        let getDataItem = app.menuItems.matching(NSPredicate(format: "title BEGINSWITH 'Get data'")).firstMatch
        XCTAssertTrue(getDataItem.waitUntilExists(Timeouts.dialog), "Menu Get data thiếu mục Get data…")
        getDataItem.click()

        let sheet = app.sheets.firstMatch
        XCTAssertTrue(sheet.waitUntilExists(Timeouts.dialog), "Hộp thoại Get data không mở")
        for kind in ["web", "mysql", "sqlServer"] {
            let connector = element(IDs.getDataConnector(kind))
            XCTAssertTrue(connector.waitUntilExists(Timeouts.ui), "Hộp thoại Get data thiếu connector '\(kind)'")
        }
        app.typeKey(XCUIKeyboardKey.escape.rawValue, modifierFlags: [])
        XCTAssertTrue(sheet.waitUntilGone(Timeouts.dialog), "Esc không đóng hộp thoại Get data")
    }
}
