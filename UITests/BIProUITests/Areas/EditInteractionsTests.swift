import XCTest

/// Edit interactions (Format ▸ Edit interactions): nút Filter/Highlight/None trên visual đích, đổi hiệu ứng, hoàn tác
/// (Phase I, US8, T091). Mã ca: UI-INTERACT-001…002 (ledger: edit-interactions).
final class EditInteractionsTests: BIProTestCase {
    private func pills() -> [XCUIElement] {
        app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'bipro.canvas.interaction.'")).allElementsBoundByIndex
    }

    private func enterEditInteractions() throws {
        try openNhom6()
        guard let source = visual(labelPrefix: "Treemap", timeout: Timeouts.ui) else { return XCTFail("Không thấy treemap") }
        source.coordinate(withNormalizedOffset: CGVector(dx: 0.03, dy: 0.03)).click()
        let tab = require(IDs.ribbonTab("format"))
        if !tab.isSelected { tab.click() }
        require(IDs.ribbonCommand("editInteractions")).click()
    }

    /// UI-INTERACT-001: bật Edit interactions hiện các nút Filter/Highlight/None trên các visual khác; tắt thì biến mất.
    func testEditInteractionsShowsAndHidesPills() throws {
        try enterEditInteractions()
        XCTAssertTrue(waitFor(Timeouts.ui) { !self.pills().isEmpty }, "Bật Edit interactions mà không hiện nút nào trên visual đích")
        require(IDs.ribbonCommand("editInteractions")).click()
        XCTAssertTrue(waitFor(Timeouts.ui) { self.pills().isEmpty }, "Tắt Edit interactions mà nút vẫn còn")
    }

    /// UI-INTERACT-002: bấm None trên một visual đích đổi hiệu ứng thành "đang chọn"; Undo trả lại.
    func testSetNoneInteractionAndUndo() throws {
        try enterEditInteractions()
        XCTAssertTrue(waitFor(Timeouts.ui) { !self.pills().isEmpty })
        // Một nút None chưa được chọn (một số visual đích đã mặc định None).
        guard let none = pills().first(where: { $0.identifier.hasSuffix(".none") && ($0.value as? String) != "Selected" }) else {
            return XCTFail("Không có nút None nào đang bỏ chọn")
        }
        let id = none.identifier
        element(id).click()
        XCTAssertTrue(waitFor(Timeouts.ui) { (self.element(id).value as? String) == "Selected" }, "Bấm None mà nút không chuyển sang đang chọn")
        element(IDs.titlebarUndo).click()
        XCTAssertTrue(waitFor(Timeouts.ui) { (self.element(id).value as? String) != "Selected" }, "Undo không trả hiệu ứng tương tác về cũ")
    }
}
