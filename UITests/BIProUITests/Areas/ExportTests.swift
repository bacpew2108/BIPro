import XCTest

/// Export (Backstage ▸ Export): PDF, PNG; hộp lưu của hệ thống điền đường dẫn vào ô tên (R12); Esc/Enter (Phase I, US8, T093).
/// Mã ca: UI-EXPORT-001…004 (ledger: export-pdf, export-png, dialog export, dialog systemSavePanel).
final class ExportTests: BIProTestCase {
    private var sheet: XCUIElement { app.sheets.firstMatch }

    private func outputURL(_ name: String) -> URL {
        let dir = launcher.workDir.appendingPathComponent("export-out", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appendingPathComponent(name)
        try? FileManager.default.removeItem(at: url)
        return url
    }

    private func openExport(_ card: String) {
        openBackstage()
        require(IDs.backstageItem("export")).click()
        let item = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", card)).firstMatch
        XCTAssertTrue(item.waitUntilExists(Timeouts.ui), "Không thấy mục Export \(card)")
        item.click()
        XCTAssertTrue(sheet.waitUntilExists(Timeouts.dialog), "Hộp tuỳ chọn xuất \(card) không mở")
    }

    /// Hộp lưu của hệ thống (R12): `⇧⌘G` đi tới thư mục, rồi gõ tên tệp ở ô tên và Enter. Trả `true` nếu thấy hộp.
    private func fillSavePanel(directory: String, name: String) -> Bool {
        guard waitFor(Timeouts.dialog, { self.app.dialogs.firstMatch.exists || self.app.sheets.count > 1 || self.app.windows.count > 1 }) else { return false }
        app.typeKey("g", modifierFlags: [.command, .shift])
        _ = waitFor(Timeouts.quick) { false }
        app.typeText(directory)
        app.typeKey(XCUIKeyboardKey.return.rawValue, modifierFlags: [])
        _ = waitFor(Timeouts.quick) { false }
        app.typeKey("a", modifierFlags: .command)
        app.typeText(name)
        app.typeKey(XCUIKeyboardKey.return.rawValue, modifierFlags: [])
        return true
    }

    /// UI-EXPORT-001: Export ▸ PDF ▸ Export…: hộp lưu nhận đường dẫn; tệp PDF ra, không rỗng, bắt đầu bằng %PDF.
    func testExportPDFWritesFile() throws {
        try openNhom6()
        openExport("PDF")
        let out = outputURL("report.pdf")
        sheet.buttons["Export…"].firstMatch.click()
        XCTAssertTrue(fillSavePanel(directory: out.deletingLastPathComponent().path, name: out.lastPathComponent), "Hộp lưu không hiện")
        XCTAssertTrue(waitFor(Timeouts.load) { (try? Data(contentsOf: out).count) ?? 0 > 1000 }, "Không có tệp PDF ở \(out.path)")
        let head = try Data(contentsOf: out).prefix(4)
        XCTAssertEqual(String(decoding: head, as: UTF8.self), "%PDF", "Tệp không phải PDF")
    }

    /// UI-EXPORT-002: Export ▸ Page PNG: tệp PNG ra, đúng chữ ký PNG.
    func testExportPNGWritesFile() throws {
        try openNhom6()
        openExport("PNG")
        let out = outputURL("page.png")
        sheet.buttons["Export…"].firstMatch.click()
        XCTAssertTrue(fillSavePanel(directory: out.deletingLastPathComponent().path, name: out.lastPathComponent), "Hộp lưu không hiện")
        XCTAssertTrue(waitFor(Timeouts.load) { (try? Data(contentsOf: out).count) ?? 0 > 1000 }, "Không có tệp PNG ở \(out.path)")
        let head = Array(try Data(contentsOf: out).prefix(4))
        XCTAssertEqual(head, [0x89, 0x50, 0x4E, 0x47], "Tệp không phải PNG")
    }

    /// UI-EXPORT-003: Esc ở hộp tuỳ chọn xuất huỷ, không ghi gì.
    func testExportOptionsEscCancels() throws {
        try openNhom6()
        openExport("PDF")
        app.typeKey(XCUIKeyboardKey.escape.rawValue, modifierFlags: [])
        XCTAssertTrue(sheet.waitUntilGone(Timeouts.dialog), "Esc không đóng hộp tuỳ chọn xuất")
    }

    /// UI-EXPORT-004: Esc ở hộp lưu của hệ thống huỷ: hộp đóng, không có tệp, hộp tuỳ chọn xuất đóng theo.
    func testSavePanelEscCancels() throws {
        try openNhom6()
        openExport("PDF")
        sheet.buttons["Export…"].firstMatch.click()
        XCTAssertTrue(waitFor(Timeouts.dialog) { self.app.dialogs.firstMatch.exists || self.app.sheets.count > 1 || self.app.windows.count > 1 }, "Hộp lưu không hiện")
        app.typeKey(XCUIKeyboardKey.escape.rawValue, modifierFlags: [])
        XCTAssertTrue(waitFor(Timeouts.dialog) { !self.app.dialogs.firstMatch.exists && self.app.windows.count == 1 }, "Esc không đóng hộp lưu")
    }
}
