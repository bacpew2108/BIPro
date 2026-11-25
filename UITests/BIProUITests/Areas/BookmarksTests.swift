import XCTest

/// Bookmarks pane (View ▸ Bookmarks): thêm từ trạng thái hiện tại, đổi tên, xoá, hoàn tác (Phase I, US8, T091).
/// Mã ca: UI-BOOKMARK-001…003 (ledger: bookmarks).
final class BookmarksTests: BIProTestCase {
    private func bookmarkRows() -> [XCUIElement] {
        app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'bipro.bookmarks.row.'")).allElementsBoundByIndex
    }

    private func openPane() {
        let tab = require(IDs.ribbonTab("view"))
        if !tab.isSelected { tab.click() }
        require(IDs.ribbonCommand("showBookmarks")).click()
        _ = require(IDs.bookmarksAdd)
    }

    /// UI-BOOKMARK-001: pane rỗng báo chưa có bookmark; bấm + thêm một bookmark; Undo gỡ.
    func testAddBookmarkAndUndo() {
        openBlankReport()
        openPane()
        XCTAssertEqual(bookmarkRows().count, 0)
        require(IDs.bookmarksAdd).click()
        XCTAssertTrue(waitFor(Timeouts.ui) { self.bookmarkRows().count == 1 }, "Bấm + mà không thêm bookmark")
        element(IDs.titlebarUndo).click()
        XCTAssertTrue(waitFor(Timeouts.ui) { self.bookmarkRows().isEmpty }, "Undo không gỡ bookmark vừa thêm")
    }

    /// UI-BOOKMARK-002: đổi tên bookmark bằng menu chuột phải ▸ Rename…, Enter xác nhận.
    func testRenameBookmark() {
        openBlankReport()
        openPane()
        require(IDs.bookmarksAdd).click()
        XCTAssertTrue(waitFor(Timeouts.ui) { self.bookmarkRows().count == 1 })
        bookmarkRows()[0].rightClick()
        let item = app.menuItems["Rename…"].firstMatch
        XCTAssertTrue(item.waitUntilExists(Timeouts.ui), "Không thấy mục Rename…")
        item.click()
        let sheet = app.sheets.firstMatch
        XCTAssertTrue(sheet.waitUntilExists(Timeouts.dialog), "Hộp đổi tên bookmark không mở")
        sheet.textFields.firstMatch.click()
        app.typeKey("a", modifierFlags: .command)
        sheet.textFields.firstMatch.typeText("Tong quan")
        app.typeKey(XCUIKeyboardKey.return.rawValue, modifierFlags: [])
        XCTAssertTrue(sheet.waitUntilGone(Timeouts.dialog), "Enter không đóng hộp đổi tên bookmark")
        XCTAssertTrue(waitFor(Timeouts.ui) { self.bookmarkRows().first?.label.contains("Tong quan") == true || self.anyStaticText("Tong quan") },
                      "Bookmark không mang tên mới")
    }

    private func anyStaticText(_ text: String) -> Bool {
        app.staticTexts.matching(NSPredicate(format: "value == %@ OR label == %@", text, text)).firstMatch.exists
    }

    /// UI-BOOKMARK-003: xoá bằng menu chuột phải ▸ Delete; Undo đưa lại.
    func testDeleteBookmarkAndUndo() {
        openBlankReport()
        openPane()
        require(IDs.bookmarksAdd).click()
        XCTAssertTrue(waitFor(Timeouts.ui) { self.bookmarkRows().count == 1 })
        bookmarkRows()[0].rightClick()
        let item = app.menuItems["Delete"].firstMatch
        XCTAssertTrue(item.waitUntilExists(Timeouts.ui), "Không thấy mục Delete")
        item.click()
        XCTAssertTrue(waitFor(Timeouts.ui) { self.bookmarkRows().isEmpty }, "Delete không xoá bookmark")
        element(IDs.titlebarUndo).click()
        XCTAssertTrue(waitFor(Timeouts.ui) { self.bookmarkRows().count == 1 }, "Undo không đưa bookmark về")
    }
}
