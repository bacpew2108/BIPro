import XCTest

/// Refresh (⇧⌘R) trên nguồn CSV đã nạp: đọc lại tệp đổi, giữ dữ liệu cũ khi nguồn mất (Phase I, US8, T089).
/// Mã ca: UI-REFRESH-001…002 (ledger: refresh, dialog refreshProgress).
final class RefreshTests: BIProTestCase {
    private var sheet: XCUIElement { app.sheets.firstMatch }

    /// ⇧⌘R (Refresh all) mở hộp tiến trình.
    private func refresh() {
        app.typeKey("r", modifierFlags: [.command, .shift])
        XCTAssertTrue(sheet.waitUntilExists(Timeouts.dialog), "⇧⌘R không mở hộp tiến trình Refresh")
    }

    /// UI-REFRESH-001: thêm 5 dòng vào tệp nguồn, Refresh: hộp tiến trình báo xong, Enter (Close) đóng, bảng có 105 dòng.
    func testRefreshPicksUpChangedSource() throws {
        let (url, table) = try loadFileSource(kind: "csv", file: "sales_100.csv")
        XCTAssertEqual(tableRowCount(table), 100, "Số dòng sau khi nạp")
        var text = try String(contentsOf: url, encoding: .utf8)
        if !text.hasSuffix("\n") { text += "\n" }
        for i in 1...5 { text += "\(9000 + i),2026-01-0\(i),North,1,Mũ,1,10.0,10.0\n" }
        try text.write(to: url, atomically: true, encoding: .utf8)
        refresh()
        XCTAssertTrue(sheet.staticTexts.matching(NSPredicate(format: "value BEGINSWITH 'Refresh complete' OR label BEGINSWITH 'Refresh complete'")).firstMatch
            .waitUntilExists(Timeouts.load), "Hộp tiến trình không báo hoàn tất")
        app.typeKey(XCUIKeyboardKey.return.rawValue, modifierFlags: [])
        XCTAssertTrue(sheet.waitUntilGone(Timeouts.dialog), "Enter không chạy Close")
        XCTAssertEqual(tableRowCount(table), 105, "Refresh không đọc lại tệp đã đổi")
    }

    /// UI-REFRESH-002: xoá tệp nguồn rồi Refresh: báo lỗi, dữ liệu cũ (100 dòng) giữ nguyên.
    func testRefreshWithMissingSourceKeepsData() throws {
        let (url, table) = try loadFileSource(kind: "csv", file: "sales_100.csv")
        XCTAssertEqual(tableRowCount(table), 100)
        try FileManager.default.removeItem(at: url)
        refresh()
        let close = sheet.buttons["Close"].firstMatch
        XCTAssertTrue(close.waitUntilExists(Timeouts.load), "Hộp tiến trình không kết thúc")
        close.click()
        XCTAssertTrue(sheet.waitUntilGone(Timeouts.dialog))
        XCTAssertEqual(tableRowCount(table), 100, "Nguồn mất mà dữ liệu cũ bị đổi")
    }
}
