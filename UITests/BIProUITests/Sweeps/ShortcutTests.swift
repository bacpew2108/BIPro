import XCTest

/// Phím tắt chỉnh visual trên canvas báo cáo (Phase I, US6, T060, T062). Mã ca `UI-KEY-nnn`.
/// Nhom6 mở ở chế độ Sửa (mặc định); tay nắm `se` chỉ hiện khi đang ở chế độ Sửa và có visual được chọn.
final class ShortcutTests: BIProTestCase {
    private func visualCount() -> Int {
        app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'bipro.canvas.visual.'")).count
    }

    /// Mở Nhom6 và chọn thẻ KPI "Tổng khách hàng" (đã chờ bố cục ổn định).
    @discardableResult
    private func selectCard() throws -> XCUIElement {
        try openNhom6()
        let card = try XCTUnwrap(visual(labelPrefix: "Card: Tổng khách hàng"))
        card.click()
        XCTAssertTrue(element(IDs.canvasHandle("se")).waitUntilExists(Timeouts.ui), "Chọn thẻ mà không thấy tay nắm (đang không ở chế độ Sửa?)")
        _ = stableFrame(of: card)
        return card
    }

    private func press(_ key: String, _ modifiers: XCUIElement.KeyModifierFlags = []) {
        app.typeKey(key, modifierFlags: modifiers)
    }

    /// UI-KEY-001 `⌘E`: bật/tắt chế độ Sửa; tắt thì tay nắm biến mất, bật lại thì hiện.
    func testCommandEToggleEditMode() throws {
        try selectCard()
        press("e", .command)
        XCTAssertTrue(element(IDs.canvasHandle("se")).waitUntilGone(Timeouts.ui), "⌘E không tắt chế độ Sửa (tay nắm còn)")
        press("e", .command)
        try XCTUnwrap(visual(labelPrefix: "Card: Tổng khách hàng")).click()
        XCTAssertTrue(element(IDs.canvasHandle("se")).waitUntilExists(Timeouts.ui), "⌘E lần hai không bật lại chế độ Sửa")
    }

    /// UI-KEY-002 `⌘D`: nhân bản visual đang chọn (thêm đúng một visual).
    func testCommandDDuplicates() throws {
        try selectCard()
        let before = visualCount()
        press("d", .command)
        XCTAssertTrue(waitFor(Timeouts.ui) { self.visualCount() == before + 1 }, "⌘D: số visual \(before) → \(visualCount()), mong đợi \(before + 1)")
    }

    /// UI-KEY-003 `⌘C` rồi `⌘V`: sao chép và dán visual (thêm một visual).
    func testCommandCVCopyPaste() throws {
        try selectCard()
        let before = visualCount()
        press("c", .command)
        press("v", .command)
        XCTAssertTrue(waitFor(Timeouts.ui) { self.visualCount() == before + 1 }, "⌘C ⌘V: số visual \(before) → \(visualCount())")
    }

    /// UI-KEY-004 `⌘X`: cắt visual (bớt một); `⌘Z` đưa lại. (NB-003: trước đây ⌘X không chạy vì canvas thiếu `onCutCommand`.)
    func testCommandXCutsVisual() throws {
        try selectCard()
        let before = visualCount()
        press("x", .command)
        XCTAssertTrue(waitFor(Timeouts.ui) { self.visualCount() == before - 1 }, "⌘X: số visual \(before) → \(visualCount())")
        press("z", .command)
        XCTAssertTrue(waitFor(Timeouts.ui) { self.visualCount() == before }, "⌘Z không đưa lại visual đã cắt")
    }

    /// UI-KEY-004b: lệnh menu Edit ▸ Cut Visual cắt được (bớt một); `⌘Z` đưa lại.
    func testMenuCutVisualAndUndoRestores() throws {
        try selectCard()
        let before = visualCount()
        app.menuBars.menuBarItems["Edit"].click()
        app.menuBars.menus.menuItems["Cut Visual"].click()
        XCTAssertTrue(waitFor(Timeouts.ui) { self.visualCount() == before - 1 }, "Cut Visual: số visual \(before) → \(visualCount())")
        press("z", .command)
        XCTAssertTrue(waitFor(Timeouts.ui) { self.visualCount() == before }, "⌘Z không đưa lại visual đã cắt")
    }

    /// UI-KEY-005 `⌘Z` và `⇧⌘Z`: hoàn tác rồi làm lại một lần kéo.
    func testUndoRedoOfMove() throws {
        let card = try selectCard()
        let start = card.frame
        EventDriver.drag(card, dx: 60, dy: 60)
        XCTAssertTrue(waitFor(Timeouts.quick) { abs(card.frame.minX - start.minX) > 20 }, "Kéo không có tác dụng")
        let moved = card.frame
        press("z", .command)
        XCTAssertTrue(waitFor(Timeouts.ui) { abs(card.frame.minX - start.minX) <= 4 }, "⌘Z không đưa về vị trí cũ")
        press("z", [.command, .shift])
        XCTAssertTrue(waitFor(Timeouts.ui) { abs(card.frame.minX - moved.minX) <= 4 }, "⇧⌘Z không làm lại lần kéo")
    }

    /// UI-KEY-006 mũi tên: nhích visual; `⇧` + mũi tên nhích bước lớn hơn.
    func testArrowKeysNudge() throws {
        let card = try selectCard()
        let x0 = card.frame.minX
        press(XCUIKeyboardKey.rightArrow.rawValue)
        XCTAssertTrue(waitFor(Timeouts.quick) { card.frame.minX > x0 + 0.5 }, "→ không nhích visual")
        let small = card.frame.minX - x0
        let x1 = card.frame.minX
        press(XCUIKeyboardKey.rightArrow.rawValue, .shift)
        XCTAssertTrue(waitFor(Timeouts.quick) { card.frame.minX - x1 > small + 0.5 }, "⇧→ không nhích bước lớn hơn →")
        let x2 = card.frame.minX
        press(XCUIKeyboardKey.leftArrow.rawValue)
        XCTAssertTrue(waitFor(Timeouts.quick) { card.frame.minX < x2 - 0.5 }, "← không nhích ngược lại")
        press(XCUIKeyboardKey.downArrow.rawValue)
        let y0 = card.frame.minY
        press(XCUIKeyboardKey.upArrow.rawValue)
        XCTAssertTrue(waitFor(Timeouts.quick) { card.frame.minY < y0 - 0.5 }, "↑ không nhích lên")
    }

    /// UI-KEY-007 `⌫`: xoá visual đang chọn; `⌘Z` đưa lại.
    func testDeleteKeyRemovesVisual() throws {
        try selectCard()
        let before = visualCount()
        press(XCUIKeyboardKey.delete.rawValue)
        XCTAssertTrue(waitFor(Timeouts.ui) { self.visualCount() == before - 1 }, "⌫: số visual \(before) → \(visualCount())")
        press("z", .command)
        XCTAssertTrue(waitFor(Timeouts.ui) { self.visualCount() == before }, "⌘Z không đưa lại visual đã xoá")
    }

    /// UI-KEY-008 `Esc`: bỏ chọn visual (tay nắm biến mất).
    func testEscapeDeselects() throws {
        try selectCard()
        press(XCUIKeyboardKey.escape.rawValue)
        XCTAssertTrue(element(IDs.canvasHandle("se")).waitUntilGone(Timeouts.ui), "Esc không bỏ chọn visual")
    }
}
