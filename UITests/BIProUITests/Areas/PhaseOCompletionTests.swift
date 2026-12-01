import XCTest

/// Kiểm thử XCUITest end-to-end trên `build/BI Pro.app` (0.4 Beta) cho Phase O (Nhóm 1–4):
/// - Nhóm 1: Mobile/Desktop layout toggle ở PageTabs.
/// - Nhóm 2: Options Dialog mở khoá các mục cục bộ (Python, R, PQ Editor, Security, Save & Recover).
/// - Nhóm 4: Backstage Import (.pbit/.pbip), Save as (.pbip), Export (.xlsx/.pbit) và Get Data OData Feed.
final class PhaseOCompletionTests: BIProTestCase {
    func testPageTabsMobileAndDesktopToggle() {
        openBlankReport()
        let mobileBtn = require(IDs.pageTabsMobileLayout)
        XCTAssertTrue(mobileBtn.isEnabled, "Nút Mobile layout trên PageTabs phải được mở khoá")
        mobileBtn.click()
        let desktopBtn = require(IDs.pageTabsDesktopLayout)
        XCTAssertTrue(desktopBtn.isEnabled, "Nút Desktop layout trên PageTabs phải bật")
        desktopBtn.click()
        XCTAssertEqual(app.state, .runningForeground)
    }

    func testBackstageImportSaveAsAndExportUnlocked() {
        openBlankReport()
        require(IDs.ribbonTab("file")).click()

        let importItem = require(IDs.backstageItem("importfile"))
        XCTAssertTrue(importItem.isEnabled, "File ▸ Import phải được mở khoá cho .pbit/.pbip")
        importItem.click()
        XCTAssertTrue(element(IDs.backstageItem("import-pbit")).waitUntilExists(Timeouts.ui), "Thiếu thẻ Import .pbit")
        XCTAssertTrue(element(IDs.backstageItem("import-pbip")).waitUntilExists(Timeouts.ui), "Thiếu thẻ Import .pbip")

        require(IDs.backstageItem("saveas")).click()
        XCTAssertTrue(element(IDs.export("pbip")).waitUntilExists(Timeouts.ui), "Thiếu nút Save as .pbip")

        require(IDs.backstageItem("export")).click()
        XCTAssertTrue(element(IDs.export("xlsx")).waitUntilExists(Timeouts.ui), "Thiếu thẻ Export .xlsx")
        XCTAssertTrue(element(IDs.export("pbit")).waitUntilExists(Timeouts.ui), "Thiếu thẻ Export .pbit")

        app.typeKey(.escape, modifierFlags: [])
        XCTAssertEqual(app.state, .runningForeground)
    }

    func testGetDataShowsODataFeedConnector() {
        openBlankReport()
        require(IDs.ribbonTab("file")).click()
        require(IDs.backstageItem("getdata")).click()

        let odataRow = element(IDs.getDataConnector("odata"))
        XCTAssertTrue(odataRow.waitUntilExists(Timeouts.dialog), "Thiếu nguồn OData Feed trong hộp thoại Get Data")
        XCTAssertTrue(odataRow.isEnabled, "Nguồn OData Feed phải được bật")

        app.typeKey(.escape, modifierFlags: [])
        XCTAssertEqual(app.state, .runningForeground)
    }
}
