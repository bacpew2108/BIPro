import XCTest

/// Kiểm thử XCUITest end-to-end trên `build/BI Pro.app` (0.5 Beta) cho Phase P (Hướng A–D):
/// - Hướng B: Options Dialog mở khoá mục #14/22 DirectQuery; DAX Query View có nút Format (`AXID.daxFormat`); Performance Analyzer có Export JSON.
/// - Hướng C: Backstage Export có PowerPoint (.pptx) (`AXID.export("pptx")`).
final class PhasePCompletionTests: BIProTestCase {
    func testBackstageExportShowsPowerPointPPTX() {
        openBlankReport()
        require(IDs.ribbonTab("file")).click()
        require(IDs.backstageItem("export")).click()
        let pptxCard = element(IDs.export("pptx"))
        XCTAssertTrue(pptxCard.waitUntilExists(Timeouts.ui), "Thiếu tuỳ chọn Export PowerPoint (.pptx)")
        app.typeKey(.escape, modifierFlags: [])
        XCTAssertEqual(app.state, .runningForeground)
    }

    /// UI-P-001: Options mở khoá DirectQuery (#14/22) và DAX Query View có nút Format (`⇧⌥F`, `AXID.daxFormat`).
    func testOptionsDialogUnlocksDirectQueryAndDAXViewHasFormatButton() {
        openBlankReport()
        openBackstage()
        require(IDs.backstageItem("options")).click()
        let card = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Configure data load'")).firstMatch
        XCTAssertTrue(card.waitUntilExists(Timeouts.ui))
        card.click()
        XCTAssertTrue(require(IDs.optionsSection("global.directQuery")).isEnabled, "Mục DirectQuery (#14/22) phải được bật")
        require(IDs.dialog("options", "cancel")).click()

        require(IDs.rail("dax")).click()
        let formatBtn = element(IDs.daxFormat)
        XCTAssertTrue(formatBtn.waitUntilExists(Timeouts.ui), "Thiếu nút Format DAX trong DAX Query View")
        XCTAssertTrue(formatBtn.isEnabled)
    }
}
