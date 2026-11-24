import XCTest

/// Kéo thả cho UI test (Phase I, D7, R6).
///
/// **Đã đo (2026-11-24, `evidence/r6-drag.md`):** API gốc của XCUITest (`click(forDuration:thenDragTo:)`) di chuyển được
/// visual (kéo 60×40 điểm → dời 61×41). Chuỗi sự kiện `CGEvent` từ tiến trình test **không có tác dụng** vì runner chạy
/// trong sandbox, nên không dùng. Mọi thao tác kéo đi qua tệp này.
enum EventDriver {
    /// Kéo từ `start` tới `end` bằng API gốc.
    static func drag(from start: XCUICoordinate, to end: XCUICoordinate, hold: TimeInterval = 0.1) {
        start.click(forDuration: hold, thenDragTo: end)
    }

    /// Kéo từ tâm (hoặc điểm chuẩn hoá) của `element` đi `dx`, `dy` điểm màn hình.
    static func drag(_ element: XCUIElement, dx: CGFloat, dy: CGFloat, from offset: CGVector = CGVector(dx: 0.5, dy: 0.5)) {
        let start = element.coordinate(withNormalizedOffset: offset)
        drag(from: start, to: start.withOffset(CGVector(dx: dx, dy: dy)))
    }

    /// Kéo rồi **giữ chuột** thêm `holdAfter` giây tại điểm cuối trước khi thả (để kiểm trạng thái "đang kéo", ví dụ BUG-06).
    /// Việc đọc trạng thái trong lúc giữ do bên gọi tự sắp xếp (xem `Regression/Bug06LiveResizeTests`).
    static func dragAndHold(from start: XCUICoordinate, to end: XCUICoordinate, holdAfter: TimeInterval) {
        start.press(forDuration: 0.1, thenDragTo: end, withVelocity: .default, thenHoldForDuration: holdAfter)
    }
}
