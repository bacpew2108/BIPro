import XCTest

/// DAX Query view: gõ truy vấn, chạy bằng nút Run và bằng `⌘↩`, đọc kết quả; truy vấn lỗi giữ trình soạn
/// (Phase I, US4, T056). Mã ca `UI-DAX-nnn`.
final class DAXQueryTests: BIProTestCase {
    /// Trình soạn DAX là `NSTextView` (CodeEditor). Gõ bằng bàn phím sau khi bấm vào nó.
    private func typeQuery(_ text: String) {
        let editor = require(IDs.daxEditor).descendants(matching: .textView).firstMatch   // mã nằm trên khung cuộn; chữ nằm trong NSTextView
        XCTAssertTrue(editor.waitUntilExists(Timeouts.ui), "Không thấy ô nhập của trình soạn DAX")
        editor.click()
        app.typeKey("a", modifierFlags: .command)       // chọn hết rồi ghi đè
        app.typeText(text)
    }

    private func openDAXView() throws {
        try openNhom6()
        require(IDs.rail("dax")).click()
        _ = require(IDs.daxEditor)
    }

    /// Chữ đang hiện trong vùng kết quả.
    private func resultTexts() -> [String] {
        element(IDs.daxResults).descendants(matching: .any).allElementsBoundByIndex
            .flatMap { [$0.label, $0.value as? String ?? ""] }.filter { !$0.isEmpty }
    }

    /// UI-DAX-001: `EVALUATE ROW("x", 1+1)` chạy bằng nút Run cho một hàng giá trị 2.
    func testRunWithButtonShowsResult() throws {
        try openDAXView()
        typeQuery("EVALUATE ROW(\"x\", 1+1)")
        require(IDs.daxRun).click()
        // Kết quả mẫu mặc định có năm 2013…2018; kết quả mới chỉ có một hàng giá trị 2 (tiêu đề cột không lộ ra AX dạng chữ).
        XCTAssertTrue(waitFor(Timeouts.ui) { !self.resultTexts().contains("2013") && self.resultTexts().contains("2") },
                      "Chưa thấy kết quả của truy vấn mới. Chữ trong vùng kết quả: \(resultTexts().prefix(20))")
    }

    /// UI-DAX-002: chạy bằng `⌘↩` cho cùng kết quả (truy vấn khác để chắc kết quả mới).
    func testRunWithCommandReturn() throws {
        try openDAXView()
        typeQuery("EVALUATE ROW(\"y\", 3*7)")
        app.typeKey(.return, modifierFlags: .command)
        XCTAssertTrue(waitFor(Timeouts.ui) { !self.resultTexts().contains("2013") && self.resultTexts().contains("21") },
                      "⌘↩ không chạy truy vấn. Chữ: \(resultTexts().prefix(20))")
    }

    /// UI-DAX-003: truy vấn sai cú pháp báo lỗi và giữ nguyên nội dung trình soạn.
    func testBrokenQueryKeepsEditor() throws {
        try openDAXView()
        typeQuery("EVALUATE ROW(\"z\", ")
        require(IDs.daxRun).click()
        XCTAssertTrue(waitFor(Timeouts.ui) {
            self.resultTexts().contains(where: { $0.localizedCaseInsensitiveContains("error") || $0.localizedCaseInsensitiveContains("lỗi") })
        }, "Không thấy thông báo lỗi. Chữ: \(resultTexts().prefix(20))")
        XCTAssertTrue(element(IDs.daxEditor).exists, "Trình soạn biến mất sau lỗi")
    }
}
