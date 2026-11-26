import XCTest

/// Hai hộp đổi tên trường (Phase I, US8, T083): đổi tên hiển thị trong một visual (menu của dòng trường ở Build pane) và hộp
/// "Đổi tên & Cập nhật tham chiếu" (mở từ ô tên ở Ribbon ▸ Table tools).
/// Mã ca: UI-MODEL-060 (fieldRename Enter/Esc), UI-MODEL-061 (renameConfirmation Esc), UI-MODEL-062 (renameConfirmation Enter + ⌘Z).
final class RenameTests: BIProTestCase {
    private var sheet: XCUIElement { app.sheets.firstMatch }

    private func tickField(_ table: String, _ column: String) {
        let row = require(IDs.dataPaneField(table: table, column: column))
        row.coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 0.5)).withOffset(CGVector(dx: 44, dy: 0)).click()
    }

    private func expandTable(_ table: String) {
        require(IDs.dataPaneTable(table)).coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).click()
    }

    private func texts(in element: XCUIElement, equalTo value: String) -> XCUIElementQuery {
        element.descendants(matching: .staticText).matching(NSPredicate(format: "value == %@ OR label == %@", value, value))
    }

    /// UI-MODEL-060: chuột phải dòng trường ▸ Rename for this visual…: Enter đổi tên hiển thị, Esc huỷ, ⌘Z đưa tên cũ về.
    func testFieldRenameInVisualWell() throws {
        try openNhom6()
        expandTable("Dim_Trans_Type")
        _ = require(IDs.dataPaneField(table: "Dim_Trans_Type", column: "operation"))
        require(IDs.visualGallery("clusteredColumnChart")).click()
        tickField("Dim_Trans_Type", "operation")
        let row = require(IDs.buildField("category", 0))
        XCTAssertTrue(texts(in: row, equalTo: "operation").firstMatch.waitUntilExists(Timeouts.ui), "Dòng trường không ghi operation")

        func openRename() {
            row.rightClick()
            let item = app.menuItems["Rename for this visual…"].firstMatch
            XCTAssertTrue(item.waitUntilExists(Timeouts.ui), "Menu dòng trường không có Rename for this visual…")
            item.click()
            XCTAssertTrue(sheet.waitUntilExists(Timeouts.dialog), "Hộp đổi tên trường không mở")
        }
        func type(_ name: String) {
            let field = sheet.textFields.firstMatch
            XCTAssertTrue(field.waitUntilExists(Timeouts.quick), "Hộp đổi tên trường không có ô nhập")
            field.click()
            app.typeKey("a", modifierFlags: .command)
            field.typeText(name)
        }

        openRename()
        type("Loai giao dich")
        app.typeKey(XCUIKeyboardKey.return.rawValue, modifierFlags: [])
        XCTAssertTrue(sheet.waitUntilGone(Timeouts.dialog), "Enter không đóng hộp đổi tên trường")
        XCTAssertTrue(texts(in: row, equalTo: "Loai giao dich").firstMatch.waitUntilExists(Timeouts.ui), "Enter mà tên hiển thị không đổi")

        openRename()
        type("KhongDoi")
        app.typeKey(XCUIKeyboardKey.escape.rawValue, modifierFlags: [])
        XCTAssertTrue(sheet.waitUntilGone(Timeouts.dialog), "Esc không đóng hộp đổi tên trường")
        XCTAssertTrue(texts(in: row, equalTo: "Loai giao dich").firstMatch.exists, "Esc mà tên hiển thị vẫn đổi")

        app.typeKey("z", modifierFlags: .command)
        XCTAssertTrue(texts(in: row, equalTo: "operation").firstMatch.waitUntilExists(Timeouts.ui), "⌘Z không đưa tên cũ về")
    }

    // MARK: Hộp Đổi tên & Cập nhật tham chiếu

    /// Table view, chọn `Dim_Trans_Type`, gõ tên mới vào ô tên bảng ở Ribbon và Enter → hộp xác nhận.
    private func openTableRenameConfirmation(newName: String) {
        let tab = require(IDs.ribbonTab("tableTools"))
        if !tab.isSelected { tab.click() }
        var field = app.textFields.matching(NSPredicate(format: "placeholderValue == 'Table name'")).firstMatch
        if !field.waitForExistence(timeout: Timeouts.quick) {
            tab.click()
            field = app.textFields.matching(NSPredicate(format: "placeholderValue == 'Table name'")).firstMatch
        }
        XCTAssertTrue(field.waitUntilExists(Timeouts.ui), "Không thấy ô tên bảng ở Table tools")
        field.click()
        app.typeKey("a", modifierFlags: .command)
        field.typeText(newName)
        app.typeKey(XCUIKeyboardKey.return.rawValue, modifierFlags: [])
        XCTAssertTrue(sheet.waitUntilExists(Timeouts.dialog), "Hộp Đổi tên & Cập nhật tham chiếu không mở")
        XCTAssertTrue(sheet.buttons["Rename & Update"].firstMatch.waitUntilExists(Timeouts.quick), "Hộp không có nút Rename & Update")
    }

    private func openDimTransTypeInTableView() throws {
        try openNhom6()
        require(IDs.rail("table")).click()
        XCTAssertTrue(element(IDs.rail("table")).waitUntil("isSelected == true", timeout: Timeouts.ui))
        expandTable("Dim_Trans_Type")
        _ = require(IDs.ribbonTab("tableTools"))
    }

    /// UI-MODEL-061: Esc ở hộp xác nhận huỷ: bảng giữ tên cũ.
    func testRenameConfirmationEscCancels() throws {
        try openDimTransTypeInTableView()
        openTableRenameConfirmation(newName: "Dim_Loai")
        app.typeKey(XCUIKeyboardKey.escape.rawValue, modifierFlags: [])
        XCTAssertTrue(sheet.waitUntilGone(Timeouts.dialog), "Esc không đóng hộp xác nhận đổi tên")
        XCTAssertTrue(element(IDs.dataPaneTable("Dim_Trans_Type")).exists, "Esc mà bảng vẫn bị đổi tên")
        XCTAssertFalse(element(IDs.dataPaneTable("Dim_Loai")).exists, "Esc mà xuất hiện bảng tên mới")
    }

    /// UI-MODEL-062: Enter (nút mặc định) đổi tên bảng; ⌘Z đưa tên cũ về trong một bước.
    func testRenameConfirmationEnterRenamesAndUndo() throws {
        try openDimTransTypeInTableView()
        openTableRenameConfirmation(newName: "Dim_Loai")
        app.typeKey(XCUIKeyboardKey.return.rawValue, modifierFlags: [])
        XCTAssertTrue(sheet.waitUntilGone(Timeouts.load), "Enter không đóng hộp xác nhận đổi tên")
        XCTAssertTrue(element(IDs.dataPaneTable("Dim_Loai")).waitUntilExists(Timeouts.load), "Enter mà Data pane không có bảng tên mới")
        XCTAssertFalse(element(IDs.dataPaneTable("Dim_Trans_Type")).exists, "Tên cũ vẫn còn trong Data pane")
        // Về Report view trước khi hoàn tác: tiêu điểm không còn ở ô tên trên Ribbon.
        require(IDs.rail("report")).click()
        XCTAssertTrue(element(IDs.rail("report")).waitUntil("isSelected == true", timeout: Timeouts.ui))
        app.typeKey("z", modifierFlags: .command)
        XCTAssertTrue(element(IDs.dataPaneTable("Dim_Trans_Type")).waitUntilExists(Timeouts.load), "⌘Z không đưa tên bảng cũ về")
        XCTAssertFalse(element(IDs.dataPaneTable("Dim_Loai")).exists, "⌘Z mà bảng tên mới vẫn còn")
    }
}
