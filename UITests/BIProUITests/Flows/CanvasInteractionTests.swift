import XCTest

/// Tương tác trên canvas báo cáo: lọc chéo, bỏ lọc, chuyển trang (Phase I, US4, T051). Mã ca `UI-CANVAS-nnn`.
final class CanvasInteractionTests: BIProTestCase {
    /// Các số của thẻ KPI (chữ lớn đầu tiên trong thẻ), theo tên thẻ.
    private func kpi(_ name: String) -> String {
        guard let card = visual(labelPrefix: "Card: \(name)", timeout: Timeouts.ui) else { return "?" }
        return card.descendants(matching: .staticText).allElementsBoundByIndex
            .map { $0.label.isEmpty ? ($0.value as? String ?? "") : $0.label }.first(where: { !$0.isEmpty }) ?? "?"
    }

    /// UI-CANVAS-001: bấm một ô của treemap lọc chéo các thẻ KPI; Filters pane có mặt.
    func testClickingTreemapCrossFiltersKPIs() throws {
        try openNhom6()
        let before = (kpi("Tổng khiếu nại"), kpi("% tranh chấp"))
        XCTAssertFalse(before.0 == "?" || before.1 == "?", "Không đọc được số ban đầu của thẻ KPI: \(before)")
        guard let tree = visual(labelPrefix: "Treemap") else { return XCTFail("Không thấy treemap") }

        tree.coordinate(withNormalizedOffset: CGVector(dx: 0.25, dy: 0.3)).click()
        XCTAssertTrue(waitFor(Timeouts.ui) { self.kpi("Tổng khiếu nại") != before.0 },
                      "Bấm ô treemap mà thẻ \"Tổng khiếu nại\" vẫn là \(before.0)")
        XCTAssertNotEqual(kpi("% tranh chấp"), before.1, "Thẻ \"% tranh chấp\" không đổi sau khi lọc chéo")
        XCTAssertTrue(element(IDs.filtersPane).exists, "Filters pane không hiện")
    }

    /// UI-CANVAS-002: bấm lại đúng ô đó bỏ lọc, các thẻ trở về số ban đầu.
    func testClickingSameTileClearsCrossFilter() throws {
        try openNhom6()
        let original = kpi("Tổng khiếu nại")
        guard let tree = visual(labelPrefix: "Treemap") else { return XCTFail("Không thấy treemap") }
        let tile = tree.coordinate(withNormalizedOffset: CGVector(dx: 0.25, dy: 0.3))

        tile.click()
        XCTAssertTrue(waitFor(Timeouts.ui) { self.kpi("Tổng khiếu nại") != original }, "Chưa lọc chéo được")
        tile.click()
        XCTAssertTrue(waitFor(Timeouts.ui) { self.kpi("Tổng khiếu nại") == original },
                      "Bấm lại ô không bỏ lọc: thẻ là \(kpi("Tổng khiếu nại")), mong đợi \(original)")
    }

    /// UI-CANVAS-003: có thanh tab trang; bấm tab trang khác thì tab đó được chọn.
    func testPageTabsSwitchPage() throws {
        try openNhom6()
        let tabs = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'bipro.pages.tab.'"))
        XCTAssertTrue(tabs.firstMatch.waitUntilExists(Timeouts.ui), "Không thấy tab trang nào")
        let all = tabs.allElementsBoundByIndex
        guard all.count >= 2 else { throw XCTSkip("Nhom6 chỉ có \(all.count) trang hiển thị") }
        let target = all[1]
        target.click()
        XCTAssertTrue(waitFor(Timeouts.ui) { target.isSelected }, "Bấm tab trang thứ hai mà nó không được chọn")
    }
}
