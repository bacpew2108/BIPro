import XCTest

/// Trang của báo cáo: thêm, đổi tên (Enter/Esc), nhân bản, xoá (Esc/xác nhận), hoàn tác (Phase I, US8, T091).
/// Mã ca: UI-PAGE-001…006 (ledger: pages-add, pages-rename, pages-duplicate, pages-delete, dialog pageRename/pageDelete).
final class PagesTests: BIProTestCase {
    private var sheet: XCUIElement { app.sheets.firstMatch }

    private func addPage() {
        let before = pageTabCount()
        let add = app.buttons["New page"].firstMatch
        XCTAssertTrue(add.waitUntilExists(Timeouts.ui), "Không thấy nút thêm trang")
        add.click()
        XCTAssertTrue(waitFor(Timeouts.ui) { self.pageTabCount() == before + 1 }, "Thêm trang: số tab \(before) → \(self.pageTabCount())")
    }

    /// Tab (theo thứ tự) ở vị trí `index`.
    private func tab(_ index: Int) -> XCUIElement { pageTabs()[index] }

    /// UI-PAGE-001: nút "+" thêm một trang và chọn trang mới; ⌘Z gỡ trang vừa thêm.
    func testAddPageAndUndo() {
        openBlankReport()
        let before = pageTabCount()
        addPage()
        app.typeKey("z", modifierFlags: .command)
        XCTAssertTrue(waitFor(Timeouts.ui) { self.pageTabCount() == before }, "⌘Z không gỡ trang vừa thêm")
    }

    /// UI-PAGE-002: bấm đúp tab mở hộp đổi tên; gõ tên mới + Enter (nút mặc định) đổi tên.
    func testRenamePageWithEnter() {
        openBlankReport()
        let page = tab(0)
        page.doubleClick()
        XCTAssertTrue(sheet.waitUntilExists(Timeouts.dialog), "Hộp đổi tên trang không mở")
        let field = sheet.textFields.firstMatch
        XCTAssertTrue(field.waitUntilExists(Timeouts.quick), "Hộp đổi tên không có ô nhập")
        field.click()
        app.typeKey("a", modifierFlags: .command)
        field.typeText("Doanh thu")
        app.typeKey(XCUIKeyboardKey.return.rawValue, modifierFlags: [])
        XCTAssertTrue(sheet.waitUntilGone(Timeouts.dialog), "Enter không đóng hộp đổi tên")
        XCTAssertTrue(waitFor(Timeouts.ui) { self.tab(0).label.contains("Doanh thu") }, "Tab không mang tên mới: \(tab(0).label)")
    }

    /// UI-PAGE-003: Esc ở hộp đổi tên huỷ, tên giữ nguyên.
    func testRenamePageEscCancels() {
        openBlankReport()
        let name = tab(0).label
        tab(0).doubleClick()
        XCTAssertTrue(sheet.waitUntilExists(Timeouts.dialog))
        sheet.textFields.firstMatch.click()
        sheet.textFields.firstMatch.typeText("KhongDoi")
        app.typeKey(XCUIKeyboardKey.escape.rawValue, modifierFlags: [])
        XCTAssertTrue(sheet.waitUntilGone(Timeouts.dialog), "Esc không đóng hộp đổi tên")
        XCTAssertEqual(tab(0).label, name, "Esc mà tên trang vẫn đổi")
    }

    /// UI-PAGE-004: menu chuột phải ▸ Nhân bản thêm một trang; ⌘Z gỡ.
    func testDuplicatePage() {
        openBlankReport()
        let before = pageTabCount()
        tab(0).rightClick()
        let item = app.menuItems["Duplicate"].firstMatch
        XCTAssertTrue(item.waitUntilExists(Timeouts.ui), "Không thấy mục Duplicate")
        item.click()
        XCTAssertTrue(waitFor(Timeouts.ui) { self.pageTabCount() == before + 1 }, "Nhân bản: số tab \(before) → \(self.pageTabCount())")
        app.typeKey("z", modifierFlags: .command)
        XCTAssertTrue(waitFor(Timeouts.ui) { self.pageTabCount() == before }, "⌘Z không gỡ trang nhân bản")
    }

    /// UI-PAGE-005: xoá trang: Esc ở hộp xác nhận huỷ; bấm Delete xoá; ⌘Z đưa lại.
    func testDeletePageEscThenConfirmThenUndo() {
        openBlankReport()
        addPage()
        let count = pageTabCount()
        func openDelete() {
            tab(count - 1).rightClick()
            let item = app.menuItems["Delete…"].firstMatch
            XCTAssertTrue(item.waitUntilExists(Timeouts.ui), "Không thấy mục Delete…")
            item.click()
            XCTAssertTrue(sheet.waitUntilExists(Timeouts.dialog), "Hộp xác nhận xoá trang không mở")
        }
        openDelete()
        app.typeKey(XCUIKeyboardKey.escape.rawValue, modifierFlags: [])
        XCTAssertTrue(sheet.waitUntilGone(Timeouts.dialog), "Esc không đóng hộp xoá trang")
        XCTAssertEqual(pageTabCount(), count, "Esc mà trang vẫn bị xoá")
        openDelete()
        sheet.buttons["Delete"].firstMatch.click()
        XCTAssertTrue(waitFor(Timeouts.ui) { self.pageTabCount() == count - 1 }, "Bấm Delete mà trang chưa bị xoá")
        app.typeKey("z", modifierFlags: .command)
        XCTAssertTrue(waitFor(Timeouts.ui) { self.pageTabCount() == count }, "⌘Z không đưa trang đã xoá về")
    }

    /// UI-PAGE-006: trang cuối cùng không xoá được (mục Delete… vô hiệu).
    func testLastPageCannotBeDeleted() {
        openBlankReport()
        XCTAssertEqual(pageTabCount(), 1)
        tab(0).rightClick()
        let item = app.menuItems["Delete…"].firstMatch
        XCTAssertTrue(item.waitUntilExists(Timeouts.ui))
        XCTAssertFalse(item.isEnabled, "Trang duy nhất mà vẫn xoá được")
        app.typeKey(XCUIKeyboardKey.escape.rawValue, modifierFlags: [])
    }

    /// UI-PAGE-007: Enter ở hộp xác nhận xoá trang KHÔNG xoá (hành động huỷ diệt không phải nút mặc định): trang còn, hộp còn; Esc đóng.
    func testDeletePageEnterDoesNotDelete() {
        openBlankReport()
        addPage()
        let count = pageTabCount()
        tab(count - 1).rightClick()
        app.menuItems["Delete…"].firstMatch.click()
        XCTAssertTrue(sheet.waitUntilExists(Timeouts.dialog))
        app.typeKey(XCUIKeyboardKey.return.rawValue, modifierFlags: [])
        _ = waitFor(Timeouts.quick) { false }
        XCTAssertEqual(pageTabCount(), count, "Enter đã xoá trang (nút huỷ diệt không được là mặc định)")
        XCTAssertTrue(sheet.exists, "Enter đóng hộp xoá trang")
        app.typeKey(XCUIKeyboardKey.escape.rawValue, modifierFlags: [])
        XCTAssertTrue(sheet.waitUntilGone(Timeouts.dialog))
    }
}
