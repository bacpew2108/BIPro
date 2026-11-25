import XCTest

/// Chủ đề báo cáo (Design ▸ Themes): chọn mẫu, mẫu được đánh dấu chọn, hoàn tác (Phase I, US8, T090). Mã ca: UI-FMT-010 (ledger: theme).
final class ThemeTests: BIProTestCase {
    /// UI-FMT-010: chọn mẫu "Executive" trong gallery chủ đề; nút Undo bật; mở lại thì mẫu đó được đánh dấu chọn; Undo gỡ.
    func testApplyThemePresetAndUndo() {
        openBlankReport()
        let tab = require(IDs.ribbonTab("design"))
        if !tab.isSelected { tab.click() }
        let gallery = require(IDs.ribbonCommand("themeGallery6"))
        XCTAssertFalse(element(IDs.titlebarUndo).isEnabled, "Báo cáo mới mà Undo đã bật")
        // Mẫu nằm trong gallery nội tuyến hoặc trong popover mở từ mũi tên của gallery.
        var tile = app.buttons["Executive"].firstMatch
        if !tile.waitForExistence(timeout: Timeouts.quick) {
            gallery.click()
            tile = app.popovers.firstMatch.buttons["Executive"].firstMatch
            XCTAssertTrue(tile.waitUntilExists(Timeouts.dialog), "Không thấy mẫu chủ đề Executive")
        }
        tile.click()
        XCTAssertTrue(element(IDs.titlebarUndo).waitUntil("isEnabled == true", timeout: Timeouts.ui), "Đổi chủ đề mà Undo không bật")
        // Mở lại: mẫu đang dùng được đánh dấu chọn.
        var again = app.buttons["Executive"].firstMatch
        if !again.waitForExistence(timeout: Timeouts.quick) {
            gallery.click()
            again = app.popovers.firstMatch.buttons["Executive"].firstMatch
            XCTAssertTrue(again.waitUntilExists(Timeouts.dialog))
        }
        XCTAssertTrue(again.isSelected, "Mẫu Executive đã áp dụng mà không được đánh dấu chọn")
        if app.popovers.count > 0 { app.typeKey(XCUIKeyboardKey.escape.rawValue, modifierFlags: []) }
        element(IDs.titlebarUndo).click()
        XCTAssertTrue(element(IDs.titlebarUndo).waitUntil("isEnabled == false", timeout: Timeouts.ui), "Undo không đưa chủ đề về trạng thái ban đầu")
    }
}
