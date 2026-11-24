import XCTest

/// Thời gian chờ chuẩn. **Cấm `sleep` cố định** trong test (trừ `EventDriver`): chờ theo điều kiện, có hạn.
enum Timeouts {
    /// Nạp báo cáo lớn (Nhom6, 54 MB).
    static let load: TimeInterval = 60
    /// Phần tử giao diện thông thường.
    static let ui: TimeInterval = 10
    /// Hộp thoại/sheet.
    static let dialog: TimeInterval = 5
    /// Điều kiện thấy ngay sau một thao tác (ví dụ đổi giao diện).
    static let quick: TimeInterval = 2
}

extension XCUIElement {
    /// Chờ phần tử xuất hiện; trả `false` khi quá hạn.
    @discardableResult
    func waitUntilExists(_ timeout: TimeInterval = Timeouts.ui) -> Bool {
        waitForExistence(timeout: timeout)
    }

    /// Chờ phần tử biến mất.
    @discardableResult
    func waitUntilGone(_ timeout: TimeInterval = Timeouts.ui) -> Bool {
        let expectation = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: self)
        return XCTWaiter().wait(for: [expectation], timeout: timeout) == .completed
    }

    /// Chờ một điều kiện trên phần tử (ví dụ `"isEnabled == true"`, `"value == 'abc'"`).
    @discardableResult
    func waitUntil(_ format: String, timeout: TimeInterval = Timeouts.ui) -> Bool {
        let expectation = XCTNSPredicateExpectation(predicate: NSPredicate(format: format), object: self)
        return XCTWaiter().wait(for: [expectation], timeout: timeout) == .completed
    }
}

/// Chờ một điều kiện tuỳ ý (đọc lại mỗi 100 ms) mà không dùng `sleep` cố định ở nơi gọi.
func waitFor(_ timeout: TimeInterval = Timeouts.ui, _ condition: @escaping () -> Bool) -> Bool {
    let deadline = Date().addingTimeInterval(timeout)
    while Date() < deadline {
        if condition() { return true }
        RunLoop.current.run(until: Date().addingTimeInterval(0.1))
    }
    return condition()
}
