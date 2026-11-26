import XCTest

/// Đo kéo di chuyển biểu đồ combo (Phase I, US9, T099; quy trình và số đo nền: `docs/ui-test/PERFORMANCE.md`).
/// Mã ca: UI-PERF-001. Chỉ chạy khi `scripts/ui-test.sh --perf` (nhóm `perf` trong `UITests/groups.txt`).
final class DragMovePerfTests: BIProTestCase {
    func testDragMoveComboChart() throws {
        let chart = try openComboChart()
        let before = stableFrame(of: chart)
        for _ in 0..<Self.perfIterations {
            EventDriver.drag(chart, dx: 120, dy: 40)
            // Kiểm phép đo không rỗng: visual thật sự dời đi rồi về xấp xỉ chỗ cũ. Chờ ổn định để cú sau bắt đầu đúng chỗ.
            XCTAssertGreaterThan(stableFrame(of: chart).minX, before.minX + 80, "Kéo mà visual không dời")
            EventDriver.drag(chart, dx: -120, dy: -40)
            XCTAssertEqual(stableFrame(of: chart).minX, before.minX, accuracy: 16)
        }
    }
}
