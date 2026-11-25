import XCTest

/// Chèn vào trang: hộp văn bản, hình khối, nút, ảnh (hộp chọn tệp của hệ thống, huỷ bằng Esc) và hoàn tác (Phase I, US8, T092).
/// Mã ca: UI-INS-001…005 (ledger: insert-textbox, insert-shape, insert-button, insert-image, dialog systemOpenPanel).
final class InsertTests: BIProTestCase {
    private func openInsertTab() {
        let tab = require(IDs.ribbonTab("insert"))
        if !tab.isSelected { tab.click() }
        XCTAssertTrue(element(IDs.ribbonCommand("textBox")).waitUntilExists(Timeouts.ui), "Ribbon Insert chưa mở")
    }

    /// UI-INS-001: Text box thêm một visual; ⌘Z gỡ.
    func testTextBoxInsertsAndUndoes() {
        openBlankReport()
        openInsertTab()
        let before = canvasVisualCount()
        require(IDs.ribbonCommand("textBox")).click()
        XCTAssertTrue(waitFor(Timeouts.ui) { self.canvasVisualCount() == before + 1 }, "Text box không thêm visual (\(before) → \(self.canvasVisualCount()))")
        app.typeKey("z", modifierFlags: .command)
        XCTAssertTrue(waitFor(Timeouts.ui) { self.canvasVisualCount() == before }, "⌘Z không gỡ hộp văn bản")
    }

    /// UI-INS-002: Shapes ▸ Rectangle / Oval / Line mỗi loại thêm một hình; ô chưa hỗ trợ (Heart) vô hiệu.
    func testShapesInsertRectangleOvalLine() {
        openBlankReport()
        openInsertTab()
        for name in ["Rectangle", "Oval", "Line"] {
            let before = canvasVisualCount()
            require(IDs.ribbonCommand("shapes")).click()
            let item = app.popovers.firstMatch.buttons[name].firstMatch
            XCTAssertTrue(item.waitUntilExists(Timeouts.dialog), "Không thấy hình \(name) trong Shapes")
            if name == "Rectangle" {
                XCTAssertFalse(app.popovers.firstMatch.buttons["Heart"].firstMatch.isEnabled, "Heart chưa hỗ trợ mà vẫn bật")
            }
            item.click()
            XCTAssertTrue(waitFor(Timeouts.ui) { self.canvasVisualCount() == before + 1 }, "Hình \(name) không thêm visual")
        }
    }

    /// UI-INS-003: Buttons ▸ Blank thêm một nút; Navigator ▸ Page navigator thêm một thanh điều hướng trang.
    func testButtonsBlankAndNavigator() {
        openBlankReport()
        openInsertTab()
        let before = canvasVisualCount()
        require(IDs.ribbonCommand("buttons")).click()
        let blank = app.menuItems["Blank"].firstMatch
        XCTAssertTrue(blank.waitUntilExists(Timeouts.dialog), "Không thấy mục Blank trong Buttons")
        blank.click()
        XCTAssertTrue(waitFor(Timeouts.ui) { self.canvasVisualCount() == before + 1 }, "Buttons ▸ Blank không thêm nút")
        require(IDs.ribbonCommand("buttons")).click()
        let navigator = app.menuItems["Navigator"].firstMatch
        XCTAssertTrue(navigator.waitUntilExists(Timeouts.dialog), "Không thấy mục Navigator")
        navigator.click()
        let page = app.menuItems["Page navigator"].firstMatch
        XCTAssertTrue(page.waitUntilExists(Timeouts.dialog), "Không thấy mục Page navigator")
        page.click()
        XCTAssertTrue(waitFor(Timeouts.ui) { self.canvasVisualCount() == before + 2 }, "Page navigator không thêm visual")
    }

    /// UI-INS-004: Image mở hộp chọn tệp của hệ thống; Esc huỷ thì không thêm gì (đường vòng R12: không điều khiển hộp).
    func testImageOpenPanelEscCancels() {
        openBlankReport()
        openInsertTab()
        let before = canvasVisualCount()
        require(IDs.ribbonCommand("image")).click()
        let panel = app.sheets.firstMatch
        let dialog = app.dialogs.firstMatch
        XCTAssertTrue(waitFor(Timeouts.dialog) { panel.exists || dialog.exists || self.app.windows.count > 1 }, "Hộp chọn ảnh không mở")
        app.typeKey(XCUIKeyboardKey.escape.rawValue, modifierFlags: [])
        XCTAssertTrue(waitFor(Timeouts.dialog) { !panel.exists && !dialog.exists }, "Esc không đóng hộp chọn ảnh")
        XCTAssertEqual(canvasVisualCount(), before, "Huỷ hộp chọn ảnh mà vẫn thêm visual")
    }
}
