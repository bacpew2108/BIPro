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

    /// Như `dragAndHold`, nhưng trong lúc chuột còn giữ thì đọc `sample()` từ một luồng nền ở các mốc `sampleAt`
    /// (giây kể từ lúc bắt đầu bấm) và trả về các giá trị đọc được. `press(...thenHoldForDuration:)` chặn luồng gọi
    /// nên phải đọc từ luồng khác (Phase I, T031, BUG-06).
    static func dragAndSample<T: Sendable>(from start: XCUICoordinate, to end: XCUICoordinate, holdAfter: TimeInterval,
                                           sampleAt: [TimeInterval], sample: @escaping @Sendable () -> T) -> [T] {
        let box = SampleBox<T>()
        let begin = Date()
        for offset in sampleAt {
            DispatchQueue.global().asyncAfter(deadline: .now() + offset) { box.append(sample()) }
        }
        dragAndHold(from: start, to: end, holdAfter: holdAfter)
        _ = begin
        return box.values
    }
}

private final class SampleBox<T: Sendable>: @unchecked Sendable {
    private let lock = NSLock()
    private var storage: [T] = []
    func append(_ v: T) { lock.lock(); storage.append(v); lock.unlock() }
    var values: [T] { lock.lock(); defer { lock.unlock() }; return storage }
}
