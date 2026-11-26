import XCTest

/// Phase J, US1 (`specs/018-j-chinh-giao-dien`): Blank report, bấm một visual thì màn "Add data to your report" ẩn, dải "Cần dữ liệu…"
/// hiện (đóng được), visual mới có viền (Format ▸ General ▸ Viền bật); xoá visual thì màn Add data hiện lại.
/// Mã ca: UI-J-001 (thêm visual), UI-J-002 (xoá visual), UI-J-003 (viền mặc định).
final class PhaseJBlankReportTests: BIProTestCase {
    private func addColumnChart() {
        let slot = require(IDs.visualGallery("clusteredColumnChart"))
        slot.click()
    }

    /// UI-J-001
    func testAddingVisualHidesAddDataAndShowsBanner() {
        openBlankReport()
        XCTAssertTrue(element(IDs.emptyCard("excel")).waitUntilExists(Timeouts.ui), "Blank report không hiện màn Add data")
        addColumnChart()
        XCTAssertTrue(element(IDs.emptyCard("excel")).waitUntilGone(Timeouts.ui), "Thêm visual mà màn Add data vẫn che trang")
        let banner = element(IDs.needDataBanner)
        XCTAssertTrue(banner.waitUntilExists(Timeouts.ui), "Không thấy dải \"Cần dữ liệu để dựng visual\"")
        require(IDs.needDataBannerClose).click()
        XCTAssertTrue(banner.waitUntilGone(Timeouts.ui), "Bấm ✕ mà dải vẫn còn")
    }

    /// UI-J-002
    func testDeletingLastVisualBringsAddDataBack() {
        openBlankReport()
        addColumnChart()
        XCTAssertTrue(element(IDs.emptyCard("excel")).waitUntilGone(Timeouts.ui), "Thêm visual mà màn Add data vẫn còn")
        app.typeKey(.delete, modifierFlags: [])
        XCTAssertTrue(element(IDs.emptyCard("excel")).waitUntilExists(Timeouts.ui), "Xoá visual cuối mà màn Add data không hiện lại")
    }

    /// UI-J-003: công tắc của thẻ Viền (Format ▸ General) bật sẵn cho visual mới.
    func testNewVisualHasBorderOn() {
        openBlankReport()
        addColumnChart()
        let tab = app.buttons["Format your visual"].firstMatch
        XCTAssertTrue(tab.waitUntilExists(Timeouts.ui), "Không thấy tab Format của Visualizations pane")
        tab.click()
        let general = app.buttons["General"].firstMatch
        XCTAssertTrue(general.waitUntilExists(Timeouts.ui), "Không thấy nhóm General của Format pane")
        general.click()
        let card = require(IDs.formatCard("border"))
        // Công tắc nằm cùng hàng tiêu đề thẻ (bên phải).
        let candidates = app.switches.allElementsBoundByIndex + app.checkBoxes.allElementsBoundByIndex
        let toggle = candidates.first { abs($0.frame.midY - card.frame.midY) < 12 && $0.frame.minX > card.frame.minX }
        XCTAssertNotNil(toggle, "Không thấy công tắc của thẻ Viền")
        let value = toggle.map { "\($0.value ?? "")" } ?? ""
        XCTAssertEqual(value, "1", "Thẻ Viền của visual mới không bật")
    }
}
