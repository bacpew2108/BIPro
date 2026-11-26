import XCTest

/// Điều kiện cố định chung của hai ca đo kéo (`docs/ui-test/PERFORMANCE.md`).
///
/// Ca chỉ tạo thao tác; số đo lấy từ signpost của app (`scripts/ui-test.sh --perf` ghi luồng `log` rồi chạy `scripts/ui_perf_summary.py`).
/// Không dùng `XCTOSSignpostMetric`: nó chỉ lấy khoảng **đầu tiên** của mỗi lượt và đã làm runner sập (2026-11-26, `research.md` R7).
extension BIProTestCase {
    /// Biểu đồ đường và cột nhóm "Vấn đề nào gây 80% khiếu nại?" ở trang D3 của Nhom6.
    static var comboChartID: String { "aabc04ac1cf734cd9e04" }
    /// Lượt đầu là làm nóng (bộ tóm tắt bỏ 2 cú kéo đầu), còn lại 5 lượt đo.
    static var perfIterations: Int { 6 }

    /// Mở Nhom6 (trang mặc định D3), chọn biểu đồ combo và chờ khung ổn định; in cỡ cửa sổ để ghi cùng số đo.
    func openComboChart() throws -> XCUIElement {
        let window = try openNhom6()
        print("PERF|window=\(Int(window.frame.width))x\(Int(window.frame.height))")
        let chart = require(IDs.canvasVisual(Self.comboChartID), timeout: Timeouts.load)
        chart.click()
        _ = require(IDs.canvasHandle("se"))                  // đã chọn: tay nắm hiện
        _ = stableFrame(of: chart)
        return chart
    }
}
