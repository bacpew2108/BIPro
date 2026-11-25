import XCTest

/// Phím tắt cấp ứng dụng: tài liệu, nhóm visual, tìm kiếm, làm mới (Phase I, US6, T060). Mã ca `UI-KEY-nnn`.
/// Hộp hệ thống (Open/Save) chỉ kiểm hộp xuất hiện rồi đóng bằng Esc, không chọn tệp (R12).
final class AppShortcutTests: BIProTestCase {
    private func press(_ key: String, _ modifiers: XCUIElement.KeyModifierFlags = []) { app.typeKey(key, modifierFlags: modifiers) }

    /// Trạng thái bật/tắt của một mục trong menu Edit; đóng menu sau khi đọc.
    private func editMenuItemEnabled(_ titlePart: String) -> Bool? {
        app.menuBars.menuBarItems["Edit"].click()
        defer { press(XCUIKeyboardKey.escape.rawValue) }
        let item = app.menuBars.menus.menuItems.matching(NSPredicate(format: "title CONTAINS %@", titlePart)).firstMatch
        return item.exists ? item.isEnabled : nil
    }

    private func windowCount() -> Int { app.windows.count }

    /// Có hộp mở/lưu của hệ thống (cửa sổ hoặc sheet có nút Cancel).
    private func panelAppears() -> Bool {
        let cancel = app.buttons["Cancel"].firstMatch
        return cancel.waitForExistence(timeout: Timeouts.dialog)
    }

    /// UI-KEY-009 `⌘G` / `⇧⌘G`: nhóm hai visual đang chọn, rồi bỏ nhóm.
    func testGroupAndUngroup() throws {
        try openNhom6()
        let first = try XCTUnwrap(visual(labelPrefix: "Card: Tổng khách hàng"))
        let second = try XCTUnwrap(visual(labelPrefix: "Card: Tổng khiếu nại"))
        first.click()
        _ = stableFrame(of: first)
        XCUIElement.perform(withKeyModifiers: .shift) { second.click() }
        XCTAssertEqual(editMenuItemEnabled("Ungroup"), false, "Trước khi nhóm, Ungroup phải vô hiệu")
        press("g", .command)
        XCTAssertTrue(waitFor(Timeouts.ui) { self.editMenuItemEnabled("Ungroup") == true }, "⌘G không tạo nhóm (Ungroup vẫn vô hiệu)")
        press("g", [.command, .shift])
        XCTAssertTrue(waitFor(Timeouts.ui) { self.editMenuItemEnabled("Ungroup") == false }, "⇧⌘G không bỏ nhóm")
    }

    /// UI-KEY-010 `⌘K`: đưa con trỏ vào ô tìm kiếm trên thanh tiêu đề.
    func testCommandKFocusesSearch() throws {
        openBlankReport()
        press("k", .command)
        app.typeText("zzz")
        let field = app.textFields.matching(NSPredicate(format: "value == 'zzz'")).firstMatch
        XCTAssertTrue(field.waitUntilExists(Timeouts.ui), "⌘K rồi gõ \"zzz\" mà ô tìm kiếm không nhận chữ")
    }

    /// UI-KEY-011 `⇧⌘R`: làm mới dữ liệu chạy mà app không sập, và lệnh vẫn dùng được sau đó.
    func testShiftCommandRRefresh() throws {
        try openNhom6()
        press("r", [.command, .shift])
        _ = waitFor(Timeouts.quick) { false }
        XCTAssertEqual(app.state, .runningForeground, "App không còn chạy sau ⇧⌘R")
        XCTAssertTrue(visual(labelPrefix: "Card: Tổng khách hàng", timeout: Timeouts.load) != nil, "Báo cáo biến mất sau khi làm mới")
    }

    /// UI-KEY-012 `⌘N`: tài liệu mới chưa lưu mở ra trong cửa sổ mới.
    func testCommandNOpensNewDocument() throws {
        openBlankReport()
        let before = windowCount()
        press("n", .command)
        XCTAssertTrue(waitFor(Timeouts.ui) { self.windowCount() == before + 1 }, "⌘N: số cửa sổ \(before) → \(windowCount())")
    }

    /// UI-KEY-013 `⌘W`: đóng cửa sổ hiện tại.
    func testCommandWClosesWindow() throws {
        openBlankReport()
        press("n", .command)
        XCTAssertTrue(waitFor(Timeouts.ui) { self.windowCount() >= 2 })
        let before = windowCount()
        press("w", .command)
        XCTAssertTrue(waitFor(Timeouts.ui) { self.windowCount() == before - 1 }, "⌘W: số cửa sổ \(before) → \(windowCount())")
    }

    /// UI-KEY-014 `⌘O`: hiện hộp Open của hệ thống; Esc đóng, không chọn tệp.
    func testCommandOOpensPanel() throws {
        openBlankReport()
        press("o", .command)
        XCTAssertTrue(panelAppears(), "⌘O không hiện hộp Open")
        press(XCUIKeyboardKey.escape.rawValue)
        XCTAssertTrue(app.buttons["Cancel"].firstMatch.waitUntilGone(Timeouts.dialog), "Esc không đóng hộp Open")
    }

    /// UI-KEY-015 `⌘S` trên tài liệu chưa lưu: hiện hộp Save; Esc đóng.
    func testCommandSOpensSavePanelForUntitled() throws {
        openBlankReport()
        press("s", .command)
        XCTAssertTrue(panelAppears(), "⌘S trên tài liệu chưa lưu không hiện hộp Save")
        press(XCUIKeyboardKey.escape.rawValue)
        XCTAssertTrue(app.buttons["Cancel"].firstMatch.waitUntilGone(Timeouts.dialog), "Esc không đóng hộp Save")
    }

    /// UI-KEY-016 `⇧⌘S`: hiện hộp Save As; Esc đóng.
    func testShiftCommandSOpensSaveAsPanel() throws {
        openBlankReport()
        press("s", [.command, .shift])
        XCTAssertTrue(panelAppears(), "⇧⌘S không hiện hộp Save As")
        press(XCUIKeyboardKey.escape.rawValue)
        XCTAssertTrue(app.buttons["Cancel"].firstMatch.waitUntilGone(Timeouts.dialog), "Esc không đóng hộp Save As")
    }

    /// UI-KEY-017 `⌘.`: huỷ truy vấn DAX đang chạy (truy vấn lồng hai vòng lặp trên 1,1 triệu hàng chạy rất lâu).
    func testCommandPeriodCancelsRunningQuery() throws {
        try openNhom6()
        require(IDs.rail("dax")).click()
        let editor = require(IDs.daxEditor).descendants(matching: .textView).firstMatch
        editor.click()
        press("a", .command)
        app.typeText("EVALUATE ROW(\"c\", SUMX(Fact_Transaction, SUMX(Fact_Transaction, 1)))")
        require(IDs.daxRun).click()
        // Khi đang chạy, nút Run đổi thành Cancel (mã `bipro.dax.run` biến mất).
        XCTAssertTrue(element(IDs.daxRun).waitUntilGone(Timeouts.ui), "Truy vấn nặng không chuyển sang trạng thái đang chạy")
        press(".", .command)
        XCTAssertTrue(element(IDs.daxRun).waitUntilExists(Timeouts.load), "⌘. không huỷ được truy vấn đang chạy (nút Run không quay lại)")
    }
}
