import XCTest

/// Data pane: mở rộng bảng, tích ô chọn trường để thêm/gỡ khỏi visual đang chọn (Phase I, US4, T053). Mã ca `UI-DATA-nnn`.
/// Kết luận đã đo (2026-11-25): nghi vấn "tích trường không thêm vào visual" từ đợt test tay là **không phải lỗi**:
/// Card mới (`cardVisual`) chỉ nhận measure ở ô Data theo quan sát Power BI nên từ chối cột `amount` kèm thông báo; visual
/// biểu đồ cột nhận cột ở ô Category và thêm bình thường.
final class DataPaneTests: BIProTestCase {
    /// Bấm vào ô tích của một trường (ô nằm cách mép trái hàng ~44 điểm; hàng không "hittable" nên bấm theo toạ độ, R5).
    private func tickField(_ table: String, _ column: String) {
        let row = require(IDs.dataPaneField(table: table, column: column))
        row.coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 0.5)).withOffset(CGVector(dx: 44, dy: 0)).click()
    }

    private func expandFactTransaction() {
        require(IDs.dataPaneTable("Fact_Transaction")).coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).click()
        _ = require(IDs.dataPaneField(table: "Fact_Transaction", column: "trans_id"))
    }

    /// Mở Nhom6, Insert ▸ New visual (biểu đồ cột nhóm, rỗng, đang được chọn).
    private func insertEmptyColumnChart() throws {
        try openNhom6()
        require(IDs.ribbonTab("insert")).click()
        let newVisual = app.buttons["New visual"].firstMatch
        XCTAssertTrue(newVisual.waitUntilExists(Timeouts.ui), "Không thấy nút New visual ở tab Insert")
        newVisual.click()
        _ = require(IDs.buildWell("category"))        // ô Category rỗng của biểu đồ cột mới
    }

    /// UI-DATA-001: tích cột `trans_id` thêm vào ô Category; bỏ tích thì gỡ.
    func testTickAddsAndUntickRemovesField() throws {
        try insertEmptyColumnChart()
        expandFactTransaction()

        tickField("Fact_Transaction", "trans_id")
        XCTAssertTrue(element(IDs.buildWell("category")).waitUntilGone(Timeouts.ui), "Tích trans_id mà ô Category vẫn trống")

        tickField("Fact_Transaction", "trans_id")
        XCTAssertTrue(element(IDs.buildWell("category")).waitUntilExists(Timeouts.ui), "Bỏ tích mà trường chưa được gỡ khỏi ô Category")
    }

    /// UI-DATA-002: Card mới chỉ nhận measure; tích cột `amount` bị từ chối kèm thông báo rõ, ô Data vẫn trống.
    func testCardRefusesColumnWithMessage() throws {
        try openNhom6()
        app.buttons["New visual"].firstMatch.click()      // tab Home: New visual = Card
        _ = require(IDs.buildWell("data"))
        expandFactTransaction()
        tickField("Fact_Transaction", "amount")
        let refusal = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'no well that accepts' OR value CONTAINS 'no well that accepts'")).firstMatch
        XCTAssertTrue(refusal.waitUntilExists(Timeouts.ui), "Không thấy thông báo từ chối khi tích cột vào Card")
        XCTAssertTrue(element(IDs.buildWell("data")).exists, "Ô Data của Card không được nhận cột")
    }
}
