import XCTest

/// Luồng Get data dùng chung cho các ca cần một nguồn tệp đã nạp (Refresh, Power Query…): mở blank report, chọn connector, điền hộp
/// chọn tệp bằng `⇧⌘G` (R12), tích mục khi Navigator có nhiều bảng, bấm Load. Trả bản sao tệp nguồn (app đọc đúng tệp này) và
/// phần tử bảng vừa vào Data pane.
extension BIProTestCase {
    func loadFileSource(kind: String, file: String, item: String? = nil) throws -> (url: URL, table: XCUIElement) {
        let source = try Fixtures.sample(file, in: launcher.workDir)
        openBlankReport()
        openBackstage()
        require(IDs.backstageItem("getdata")).click()
        XCTAssertTrue(app.sheets.firstMatch.waitUntilExists(Timeouts.dialog), "Hộp Get data không mở")
        require(IDs.getDataConnector(kind)).click()
        app.buttons["Connect"].firstMatch.click()
        XCTAssertTrue(waitFor(Timeouts.dialog) { self.app.dialogs.firstMatch.exists || self.app.sheets.count > 1 || self.app.windows.count > 1 }, "Hộp chọn tệp không hiện")
        app.typeKey("g", modifierFlags: [.command, .shift])
        _ = waitFor(Timeouts.quick) { false }
        app.typeText(source.path)
        app.typeKey(XCUIKeyboardKey.return.rawValue, modifierFlags: [])
        _ = waitFor(Timeouts.quick) { false }
        app.typeKey(XCUIKeyboardKey.return.rawValue, modifierFlags: [])
        let load = app.buttons["Load"].firstMatch
        XCTAssertTrue(load.waitUntilExists(Timeouts.load), "\(kind): không tới được Navigator")
        if let item {
            let label = app.staticTexts.matching(NSPredicate(format: "value == %@ OR label == %@", item, item)).firstMatch
            XCTAssertTrue(label.waitUntilExists(Timeouts.ui), "\(kind): không thấy mục \(item)")
            for offset in [-35.0, -39.0, -43.0, -31.0] where !load.isEnabled {
                label.coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 0.5)).withOffset(CGVector(dx: offset, dy: 0)).click()
                _ = load.waitUntil("isEnabled == true", timeout: Timeouts.quick)
            }
        }
        load.click()
        XCTAssertTrue(app.buttons["Load"].firstMatch.waitUntilGone(Timeouts.load), "\(kind): Load không đóng hộp")
        let table = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'bipro.datapane.table.'")).firstMatch
        XCTAssertTrue(table.waitUntilExists(Timeouts.load), "\(kind): Data pane không có bảng sau khi Load")
        return (source, table)
    }

    /// Số dòng của bảng (Table view ▸ chọn bảng ▸ chữ "N rows" ở thanh trên).
    func tableRowCount(_ table: XCUIElement) -> Int? {
        let rail = require(IDs.rail("table"))
        if !rail.isSelected { rail.click() }
        XCTAssertTrue(element(IDs.rail("table")).waitUntil("isSelected == true", timeout: Timeouts.ui))
        require(table.identifier).coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).click()
        let label = app.staticTexts.matching(NSPredicate(format: "value ENDSWITH ' rows' OR label ENDSWITH ' rows'")).firstMatch
        guard label.waitUntilExists(Timeouts.load) else { return nil }
        return Int(((label.value as? String) ?? label.label).filter(\.isNumber))
    }
}
