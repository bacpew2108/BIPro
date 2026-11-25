import XCTest

/// Tìm khung visual trên canvas theo tiền tố nhãn trợ năng (ví dụ `Card: Tổng khách hàng`, `Column chart`).
/// Nhiều visual có thể khớp (thẻ phụ "Sub Label"…), nên lấy phần tử có diện tích lớn nhất. Bản hiện tại có mã
/// `bipro.canvas.visual.<id>` nên trả phần tử theo mã (bền khi chọn/kéo); bản cũ (không có mã) trả phần tử theo chỉ số.
extension BIProTestCase {
    func visual(labelPrefix: String, timeout: TimeInterval = Timeouts.load) -> XCUIElement? {
        let query = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", labelPrefix))
        guard query.firstMatch.waitForExistence(timeout: timeout) else { return nil }
        let matches = query.allElementsBoundByIndex
        let biggest = matches.max { $0.frame.width * $0.frame.height < $1.frame.width * $1.frame.height }
        if let id = biggest?.identifier, id.hasPrefix("bipro.canvas.visual.") { return element(id) }
        return biggest
    }

    /// Chờ khung của phần tử ngừng đổi (bố cục ổn định sau khi chọn visual làm trang co lại).
    func stableFrame(of element: XCUIElement, timeout: TimeInterval = Timeouts.ui) -> CGRect {
        var last = element.frame
        _ = waitFor(timeout) {
            let now = element.frame
            defer { last = now }
            return abs(now.minX - last.minX) < 0.5 && abs(now.minY - last.minY) < 0.5 && abs(now.width - last.width) < 0.5
        }
        return element.frame
    }
}
