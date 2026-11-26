import XCTest

/// Copy/Paste ở Home, Align và Group ở Format (cần chọn nhiều visual) (Phase I, US8, T092).
/// Mã ca: UI-INS-010…012, UI-INS-013 (Cut/Paste sang trang khác), UI-INS-014 (Format painter) (ledger: ribbon paste, align, group; containers clipboardStack…).
final class ArrangeTests: BIProTestCase {
    private func tab(_ id: String) {
        let t = require(IDs.ribbonTab(id))
        if !t.isSelected { t.click() }
    }

    /// UI-INS-010: chọn một thẻ, Copy rồi Paste (Home) thêm một visual; Undo gỡ.
    func testCopyPasteAddsAVisual() throws {
        try openNhom6()
        guard let card = visual(labelPrefix: "Card: Tổng khách hàng", timeout: Timeouts.ui) else { return XCTFail("Không thấy thẻ") }
        card.coordinate(withNormalizedOffset: CGVector(dx: 0.03, dy: 0.03)).click()
        tab("home")
        let before = canvasVisualCount()
        element(IDs.ribbonCommand("copy")).click()
        let paste = element(IDs.ribbonCommand("paste"))
        XCTAssertTrue(paste.waitUntil("isEnabled == true", timeout: Timeouts.ui), "Đã Copy mà Paste vẫn tắt")
        paste.click()
        XCTAssertTrue(waitFor(Timeouts.ui) { self.canvasVisualCount() > before }, "Paste không thêm visual (\(before) → \(self.canvasVisualCount()))")
        element(IDs.titlebarUndo).click()
        XCTAssertTrue(waitFor(Timeouts.ui) { self.canvasVisualCount() == before }, "Undo không gỡ visual vừa dán")
    }

    /// Chọn hai thẻ (bấm thẻ thứ nhất, Shift-bấm thẻ thứ hai); trả hai phần tử.
    private func selectTwoCards(_ first: String = "Card: Tổng khách hàng", _ second: String = "Card: Tổng khiếu nại") throws -> (XCUIElement, XCUIElement) {
        try openNhom6()
        guard let a = visual(labelPrefix: first, timeout: Timeouts.ui),
              let b = visual(labelPrefix: second, timeout: Timeouts.ui) else { throw XCTSkip("Không thấy hai visual \(first), \(second)") }
        a.coordinate(withNormalizedOffset: CGVector(dx: 0.03, dy: 0.03)).click()
        XCUIElement.perform(withKeyModifiers: .shift) { b.coordinate(withNormalizedOffset: CGVector(dx: 0.03, dy: 0.03)).click() }
        return (a, b)
    }

    /// UI-INS-011: chọn hai thẻ, Format ▸ Align ▸ Align top đưa hai thẻ về cùng mép trên.
    func testAlignTopLevelsTwoCards() throws {
        // Hai thẻ KPI của Nhom6 đã cùng mép trên (phép kiểm sẽ vô nghĩa): dùng treemap (hàng dưới) và biểu đồ kết hợp (hàng trên).
        let (a, b) = try selectTwoCards("Treemap", "Combo chart")
        XCTAssertGreaterThan(abs(a.frame.minY - b.frame.minY), 5, "Hai visual đã cùng mép trên từ đầu")
        tab("format")
        element(IDs.ribbonCommand("align")).click()
        let item = app.menuItems["Align top"].firstMatch
        XCTAssertTrue(item.waitUntilExists(Timeouts.dialog), "Không thấy mục Align top")
        item.click()
        XCTAssertTrue(waitFor(Timeouts.ui) { abs(a.frame.minY - b.frame.minY) < 1 }, "Align top mà hai thẻ lệch mép trên: \(a.frame.minY) và \(b.frame.minY)")
    }

    /// UI-INS-012: chọn hai thẻ, Format ▸ Group đổi số visual trên canvas hoặc bật Undo; Undo trả lại.
    func testGroupTwoCardsAndUndo() throws {
        // Các thẻ KPI của Nhom6 nằm sẵn trong nhóm (không gộp được): dùng treemap và biểu đồ kết hợp.
        _ = try selectTwoCards("Treemap", "Combo chart")
        tab("format")
        let undo = element(IDs.titlebarUndo)
        let group = element(IDs.ribbonCommand("group"))
        XCTAssertTrue(group.waitUntil("isEnabled == true", timeout: Timeouts.ui), "Group vẫn tắt dù đã chọn hai visual")
        // Nút Group có menu thả xuống (Group / Ungroup / Merge): chọn mục "Group".
        group.click()
        let item = app.menuItems["Group"].firstMatch
        XCTAssertTrue(item.waitUntilExists(Timeouts.dialog), "Không thấy mục Group trong menu của nút Group")
        item.click()
        XCTAssertTrue(undo.waitUntil("isEnabled == true", timeout: Timeouts.ui), "Group mà Undo không bật")
        undo.click()
    }

    /// UI-INS-013: chọn thẻ, Home ▸ Cut gỡ thẻ khỏi trang; thêm trang mới, Paste đưa thẻ vào trang mới.
    func testCutPasteToAnotherPage() throws {
        try openNhom6()
        guard let card = visual(labelPrefix: "Card: Tổng khách hàng", timeout: Timeouts.ui) else { return XCTFail("Không thấy thẻ") }
        card.coordinate(withNormalizedOffset: CGVector(dx: 0.03, dy: 0.03)).click()
        tab("home")
        let before = canvasVisualCount()
        element(IDs.ribbonCommand("cut")).click()
        XCTAssertTrue(waitFor(Timeouts.ui) { self.canvasVisualCount() == before - 1 }, "Cut không gỡ thẻ khỏi trang (\(before) → \(self.canvasVisualCount()))")
        let newPage = app.buttons["New page"].firstMatch
        XCTAssertTrue(newPage.waitUntilExists(Timeouts.ui), "Không thấy nút New page")
        newPage.click()
        XCTAssertTrue(waitFor(Timeouts.ui) { self.canvasVisualCount() == 0 }, "Trang mới không trống (\(self.canvasVisualCount()) visual)")
        let paste = element(IDs.ribbonCommand("paste"))
        XCTAssertTrue(paste.waitUntil("isEnabled == true", timeout: Timeouts.ui), "Đã Cut mà Paste vẫn tắt")
        paste.click()
        XCTAssertTrue(waitFor(Timeouts.ui) { self.canvasVisualCount() == 1 }, "Paste không đưa thẻ vào trang mới (\(self.canvasVisualCount()) visual)")
        XCTAssertNotNil(visual(labelPrefix: "Card: Tổng khách hàng", timeout: Timeouts.ui), "Thứ dán vào trang mới không phải thẻ đã cắt")
    }

    /// UI-INS-014: chọn thẻ, Format painter, bấm thẻ khác: áp định dạng thành một bước hoàn tác (Undo bật), Undo trả lại.
    func testFormatPainterAppliesAsOneUndoStep() throws {
        try openNhom6()
        guard let source = visual(labelPrefix: "Card: Tổng khách hàng", timeout: Timeouts.ui),
              let target = visual(labelPrefix: "Card: Tổng khiếu nại", timeout: Timeouts.ui) else { return XCTFail("Không thấy hai thẻ") }
        let undo = element(IDs.titlebarUndo)
        XCTAssertFalse(undo.isEnabled, "Vừa mở tệp mà Undo đã bật")
        source.coordinate(withNormalizedOffset: CGVector(dx: 0.03, dy: 0.03)).click()
        tab("home")
        element(IDs.ribbonCommand("formatPainter")).click()
        XCTAssertFalse(undo.isEnabled, "Bật Format painter mà đã sinh bước hoàn tác")
        target.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).click()
        XCTAssertTrue(undo.waitUntil("isEnabled == true", timeout: Timeouts.ui), "Bấm visual đích mà Format painter không áp (Undo không bật)")
        undo.click()
        XCTAssertTrue(undo.waitUntil("isEnabled == false", timeout: Timeouts.ui), "Undo không gỡ bước Format painter")
    }
}
