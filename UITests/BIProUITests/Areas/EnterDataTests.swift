import XCTest

/// Enter Data (Home ▸ Enter data): gõ bảng nhỏ, Enter (Load) tạo bảng; Esc khi có dữ liệu hỏi xác nhận (Phase I, US8, T087).
/// Mã ca: UI-GETDATA-020 (Enter Load), UI-GETDATA-021 (Esc hỏi xác nhận) (ledger: enter-data, dialog enterData).
final class EnterDataTests: BIProTestCase {
    private var sheet: XCUIElement { app.sheets.firstMatch }

    private func openEnterData() {
        let button = app.buttons["Enter data"].firstMatch
        XCTAssertTrue(button.waitUntilExists(Timeouts.ui), "Không thấy nút Enter data")
        button.click()
        XCTAssertTrue(sheet.waitUntilExists(Timeouts.dialog), "Hộp Create Table không mở")
    }

    /// Điền tên bảng rồi dán dữ liệu từ clipboard (lưới ô nhập không lộ từng ô cho XCUITest): dòng đầu thành tiêu đề cột.
    private func fill(name: String) {
        let nameField = sheet.textFields.element(boundBy: 0)
        XCTAssertTrue(nameField.waitUntilExists(Timeouts.ui), "Không thấy ô tên bảng")
        nameField.click()
        app.typeKey("a", modifierFlags: .command)
        nameField.typeText(name)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString("Ten\tTuoi\nAn\t20\nBinh\t30\n", forType: .string)
        sheet.buttons["Paste"].firstMatch.click()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "value BEGINSWITH 'The first row of pasted data' OR label BEGINSWITH 'The first row of pasted data'")).firstMatch
            .waitUntilExists(Timeouts.ui), "Dán dữ liệu mà không có thông báo dòng đầu thành tiêu đề")
    }

    /// UI-GETDATA-020: gõ dữ liệu, Enter (Load) đóng hộp và bảng mới vào Data pane.
    func testEnterLoadsATable() throws {
        openBlankReport()
        openEnterData()
        fill(name: "EnterTest")
        app.typeKey(XCUIKeyboardKey.return.rawValue, modifierFlags: [])
        XCTAssertTrue(sheet.waitUntilGone(Timeouts.load), "Enter không chạy Load và đóng hộp")
        let table = require(IDs.dataPaneTable("EnterTest"), timeout: Timeouts.load)
        require(IDs.rail("table")).click()
        table.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).click()
        let rows = app.staticTexts.matching(NSPredicate(format: "value == '2 rows' OR label == '2 rows'")).firstMatch
        XCTAssertTrue(rows.waitUntilExists(Timeouts.ui), "Bảng EnterTest không có 2 dòng dữ liệu")
    }

    /// UI-GETDATA-021: Esc khi hộp còn trống đóng ngay; khi đã gõ dữ liệu thì hỏi xác nhận, "No" giữ hộp, "Yes" bỏ.
    func testEscAsksBeforeDiscardingTypedData() throws {
        openBlankReport()
        openEnterData()
        app.typeKey(XCUIKeyboardKey.escape.rawValue, modifierFlags: [])
        XCTAssertTrue(sheet.waitUntilGone(Timeouts.dialog), "Esc không đóng hộp Enter Data còn trống")
        openEnterData()
        fill(name: "EnterEsc")
        app.typeKey(XCUIKeyboardKey.escape.rawValue, modifierFlags: [])
        let no = app.sheets.buttons["No"].firstMatch
        XCTAssertTrue(no.waitUntilExists(Timeouts.dialog), "Esc khi đã gõ dữ liệu mà không hỏi xác nhận bỏ")
        no.click()
        XCTAssertTrue(sheet.exists, "Chọn No mà hộp vẫn bị đóng")
        app.typeKey(XCUIKeyboardKey.escape.rawValue, modifierFlags: [])
        let yes = app.sheets.buttons["Yes"].firstMatch
        XCTAssertTrue(yes.waitUntilExists(Timeouts.dialog))
        yes.click()
        XCTAssertTrue(sheet.waitUntilGone(Timeouts.dialog), "Chọn Yes mà hộp không đóng")
        XCTAssertFalse(element(IDs.dataPaneTable("EnterEsc")).exists, "Bỏ hộp mà bảng vẫn được tạo")
    }
}
