import XCTest

/// Đo kéo đổi cỡ biểu đồ combo bằng tay nắm góc dưới-phải (Phase I, US9, T099; `docs/ui-test/PERFORMANCE.md`).
/// Mã ca: UI-PERF-002. Chỉ chạy khi `scripts/ui-test.sh --perf`.
final class DragResizePerfTests: BIProTestCase {
    func testDragResizeComboChart() throws {
        let chart = try openComboChart()
        let before = stableFrame(of: chart)
        // Tay nắm `se` nằm đúng góc dưới-phải. Không kéo theo phần tử `bipro.canvas.handle.se`: khung trợ năng của nó phủ cả canvas
        // (do `.position`), tâm của khung rơi giữa trang.
        let corner = CGVector(dx: 1, dy: 1)
        for _ in 0..<Self.perfIterations {
            EventDriver.drag(chart, dx: -120, dy: -60, from: corner)
            // Kiểm phép đo không rỗng: visual thật sự co lại rồi trở về xấp xỉ cỡ đầu. Chờ ổn định để cú sau bắt đầu đúng góc.
            XCTAssertLessThan(stableFrame(of: chart).width, before.width - 80, "Kéo góc vào mà visual không co")
            EventDriver.drag(chart, dx: 120, dy: 60, from: corner)
            XCTAssertEqual(stableFrame(of: chart).width, before.width, accuracy: 12)
        }
    }
}
