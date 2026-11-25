import XCTest

/// Esc đóng (nút huỷ), Enter chạy nút mặc định, của các hộp thoại/sheet (Phase I, US6, T064). Mã ca `UI-KEY-DLG-nnn`.
/// Hộp thoại là `sheet` của cửa sổ chính; mỗi ca mở hộp bằng cách người dùng thật mở, gõ Esc, kiểm sheet biến mất mà tài liệu không đổi.
final class DialogKeyTests: BIProTestCase {
    private var sheet: XCUIElement { app.sheets.firstMatch }

    /// Mở hộp bằng `open`, kiểm sheet hiện, gõ Esc, kiểm sheet biến mất.
    private func assertEscCloses(_ name: String, file: StaticString = #filePath, line: UInt = #line, open: () -> Void) {
        open()
        XCTAssertTrue(sheet.waitUntilExists(Timeouts.dialog), "Hộp `\(name)` không mở", file: file, line: line)
        app.typeKey(XCUIKeyboardKey.escape.rawValue, modifierFlags: [])
        XCTAssertTrue(sheet.waitUntilGone(Timeouts.dialog), "Esc không đóng hộp `\(name)`", file: file, line: line)
    }

    private func clickRibbon(_ label: String) {
        let button = app.buttons[label].firstMatch
        XCTAssertTrue(button.waitUntilExists(Timeouts.ui), "Không thấy nút Ribbon `\(label)`")
        button.click()
    }

    /// UI-KEY-DLG-001: Enter data (Home).
    func testEnterDataEsc() throws {
        try openNhom6()
        assertEscCloses("enterData") { clickRibbon("Enter data") }
    }

    /// UI-KEY-DLG-002: Quick measure (Home).
    func testQuickMeasureEsc() throws {
        try openNhom6()
        assertEscCloses("quickMeasure") { clickRibbon("Quick measure") }
    }

    /// UI-KEY-DLG-003: Get data (Backstage ▸ Get data).
    func testGetDataEsc() throws {
        try openNhom6()
        assertEscCloses("getData") { openBackstage(); require(IDs.backstageItem("getdata")).click() }
    }

    /// UI-KEY-DLG-004: Options (Backstage ▸ Options and settings ▸ Options): Esc huỷ; mở lại, Enter chạy nút OK và đóng.
    func testOptionsEscAndEnter() throws {
        openBlankReport()
        func openOptions() {
            openBackstage()
            require(IDs.backstageItem("options")).click()
            app.buttons.matching(NSPredicate(format: "label CONTAINS 'Configure data load'")).firstMatch.click()
            _ = require(IDs.optionsSection("global.dataLoad"))
        }
        openOptions()
        app.typeKey(XCUIKeyboardKey.escape.rawValue, modifierFlags: [])
        XCTAssertTrue(element(IDs.optionsSection("global.dataLoad")).waitUntilGone(Timeouts.dialog), "Esc không đóng hộp Options")
        openOptions()
        app.typeKey(XCUIKeyboardKey.return.rawValue, modifierFlags: [])
        XCTAssertTrue(element(IDs.optionsSection("global.dataLoad")).waitUntilGone(Timeouts.dialog), "Enter không chạy nút OK của hộp Options")
    }

    /// UI-KEY-DLG-005: Manage relationships (Modeling).
    func testManageRelationshipsEsc() throws {
        try openNhom6()
        require(IDs.ribbonTab("modeling")).click()
        assertEscCloses("manageRelationships") { clickRibbon("Manage relationships") }
    }

    /// UI-KEY-DLG-006: Manage roles (Modeling).
    func testManageRolesEsc() throws {
        try openNhom6()
        require(IDs.ribbonTab("modeling")).click()
        assertEscCloses("manageRoles") { clickRibbon("Manage roles") }
    }

    /// UI-KEY-DLG-007: Welcome Guide (Settings ▸ Show Welcome Guide).
    func testOnboardingEsc() throws {
        openBlankReport()
        app.typeKey(",", modifierFlags: .command)
        let show = app.buttons["Show Welcome Guide"].firstMatch
        XCTAssertTrue(show.waitUntilExists(Timeouts.ui), "Không thấy nút Show Welcome Guide")
        show.click()
        XCTAssertTrue(app.windows.matching(NSPredicate(format: "title CONTAINS 'Untitled'")).firstMatch.waitUntilExists(Timeouts.ui))
        // Hướng dẫn hiện như sheet của cửa sổ tài liệu (hoặc lớp phủ): Esc phải đóng được.
        XCTAssertTrue(sheet.waitUntilExists(Timeouts.dialog), "Welcome Guide không hiện như sheet")
        app.typeKey(XCUIKeyboardKey.escape.rawValue, modifierFlags: [])
        XCTAssertTrue(sheet.waitUntilGone(Timeouts.dialog), "Esc không đóng Welcome Guide")
    }
}
