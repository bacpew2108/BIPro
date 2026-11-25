import CryptoKit
import XCTest

/// Lưu (⌘S), Lưu thành (⇧⌘S), mở lại, xuất CSV (Phase I, US8, T093). Mã ca: UI-FILE-001…003, UI-EXPORT-005
/// (ledger: save, save-as, reopen, export-csv). Hộp lưu của hệ thống điền bằng ⇧⌘G (R12); chạy trên bản sao Nhom6.
final class FileTests: BIProTestCase {
    private func sha(_ url: URL) throws -> String {
        SHA256.hash(data: try Data(contentsOf: url)).map { String(format: "%02x", $0) }.joined()
    }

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

    private func outDir() -> URL {
        let dir = launcher.workDir.appendingPathComponent("file-out", isDirectory: true)
        try? FileManager.default.removeItem(at: dir)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    private func insertTextBox() {
        let tab = require(IDs.ribbonTab("insert"))
        if !tab.isSelected { tab.click() }
        require(IDs.ribbonCommand("textBox")).click()
    }

    /// UI-FILE-001: thêm hộp văn bản rồi ⌘S ghi vào tệp đang mở (băm đổi).
    func testSaveWritesTheOpenFile() throws {
        try openNhom6()
        let file = launcher.workDir.appendingPathComponent("Nhom6_work.pbix")
        let before = try sha(file)
        let visuals = canvasVisualCount()
        insertTextBox()
        XCTAssertTrue(waitFor(Timeouts.ui) { self.canvasVisualCount() == visuals + 1 })
        app.typeKey("s", modifierFlags: .command)
        XCTAssertTrue(waitFor(Timeouts.load) { (try? self.sha(file)) != before }, "⌘S mà tệp không đổi")
    }

    /// UI-FILE-002: Lưu thành bản sao: tệp mới ra, tệp gốc giữ nguyên (SHA), cửa sổ mới mở lại đủ visual.
    func testSaveAsWritesCopyAndReopens() throws {
        try openNhom6()
        let original = launcher.workDir.appendingPathComponent("Nhom6_work.pbix")
        let before = try sha(original)
        let visuals = canvasVisualCount()
        insertTextBox()
        XCTAssertTrue(waitFor(Timeouts.ui) { self.canvasVisualCount() == visuals + 1 })
        let dir = outDir()
        app.typeKey("s", modifierFlags: [.command, .shift])
        XCTAssertTrue(fillSavePanel(directory: dir.path, name: "copy.pbix"), "Hộp Lưu thành không hiện")
        let copy = dir.appendingPathComponent("copy.pbix")
        XCTAssertTrue(waitFor(Timeouts.load) { (try? Data(contentsOf: copy).count) ?? 0 > 10_000 }, "Không có bản sao ở \(copy.path)")
        XCTAssertEqual(try sha(original), before, "Tệp gốc bị ghi khi Lưu thành")
        // Bản sao mở lại trong cửa sổ mới: có đủ visual (gốc + hộp văn bản vừa thêm).
        XCTAssertTrue(waitFor(Timeouts.load) { self.app.windows.matching(NSPredicate(format: "title CONTAINS 'copy'")).count > 0 }, "Bản sao không mở thành cửa sổ mới")
        XCTAssertTrue(waitFor(Timeouts.load) { self.canvasVisualCount() == visuals + 1 }, "Bản sao mở lại thiếu visual: \(self.canvasVisualCount()) ≠ \(visuals + 1)")
    }

    /// UI-EXPORT-005: chọn một visual, Export ▸ Visual Data to CSV…: tệp CSV ra, có dòng tiêu đề và ít nhất một dòng dữ liệu.
    func testExportVisualDataToCSV() throws {
        try openNhom6()
        guard let chart = visual(labelPrefix: "Bar chart", timeout: Timeouts.ui) else { return XCTFail("Không thấy biểu đồ thanh") }
        chart.coordinate(withNormalizedOffset: CGVector(dx: 0.03, dy: 0.03)).click()
        openBackstage()
        require(IDs.backstageItem("export")).click()
        let item = app.buttons.matching(NSPredicate(format: "label CONTAINS 'CSV'")).firstMatch
        XCTAssertTrue(item.waitUntilExists(Timeouts.ui), "Không thấy mục Visual Data to CSV")
        XCTAssertTrue(item.waitUntil("isEnabled == true", timeout: Timeouts.ui), "Mục CSV vẫn tắt dù đã chọn visual")
        item.click()
        let dir = outDir()
        XCTAssertTrue(fillSavePanel(directory: dir.path, name: "visual.csv"), "Hộp lưu CSV không hiện")
        let csv = dir.appendingPathComponent("visual.csv")
        XCTAssertTrue(waitFor(Timeouts.load) { (try? Data(contentsOf: csv).count) ?? 0 > 10 }, "Không có tệp CSV")
        let lines = try String(contentsOf: csv, encoding: .utf8).components(separatedBy: .newlines).filter { !$0.isEmpty }
        XCTAssertGreaterThanOrEqual(lines.count, 2, "CSV thiếu dòng dữ liệu")
    }
}
