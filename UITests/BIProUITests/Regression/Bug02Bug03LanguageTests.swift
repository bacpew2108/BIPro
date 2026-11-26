import XCTest

/// UI-REG-002 / UI-REG-003 (BUG-02, BUG-03): chuỗi Việt và Anh không được lẫn nhau trên cùng một màn.
/// BUG-02: đổi sang Tiếng Việt khi đang chạy mà thẻ "Add data" vẫn tiếng Anh. BUG-03: giao diện English mà nhãn well
/// của visual rỗng vẫn là "DỮ LIỆU".
final class Bug02Bug03LanguageTests: BIProTestCase {
    /// Cụm tiếng Anh không được xuất hiện khi giao diện là Tiếng Việt.
    private let forbiddenEnglish = ["Import data from Excel", "Import data from SQL Server", "Paste data into a blank table",
                                    "Try a sample dataset", "Get data from another source"]

    /// UI-REG-002a: mở thẳng bằng Tiếng Việt.
    func testVietnameseLaunchHasNoEnglishAddDataCards() throws {
        launchApp(LaunchOptions(language: "vi"))
        require(IDs.startCard("blank")).click()
        XCTAssertTrue(app.windows.firstMatch.waitUntilExists(Timeouts.ui))
        let texts = try mainWindowTexts(waitingFor: { $0.contains(where: { $0.contains("Thêm dữ liệu") }) })
        assertNoForbidden(texts, in: "Add data (vi, mở thẳng)")
    }

    /// UI-REG-002b: mở bằng English rồi đổi sang Tiếng Việt khi đang chạy (đúng cách lỗi xuất hiện).
    func testSwitchingToVietnameseAtRuntimeUpdatesAddDataCards() throws {
        launchApp(LaunchOptions(language: "en"))
        require(IDs.startCard("blank")).click()
        _ = try mainWindowTexts(waitingFor: { $0.contains("Import data from Excel") })   // đang là tiếng Anh, có đủ thẻ

        app.typeKey(",", modifierFlags: .command)
        require(IDs.settingsLanguage("vi")).click()
        let texts = try mainWindowTexts(waitingFor: { $0.contains(where: { $0.contains("Nhập dữ liệu từ Excel") }) || !$0.contains("Import data from Excel") })
        let png = launcher.workDir.appendingPathComponent("bug02-after-switch.png")
        try? require(IDs.windowMain).screenshot().pngRepresentation.write(to: png)
        print("BIPRO_ARTIFACT \(png.path)")
        assertNoForbidden(texts, in: "Add data (đổi sang vi khi đang chạy)")
        XCTAssertTrue(texts.contains("Nhập dữ liệu từ Excel"), "Thiếu thẻ tiếng Việt \"Nhập dữ liệu từ Excel\". Chữ đang có: \(texts.prefix(40))")
    }

    /// UI-REG-003: giao diện English, visual rỗng mới: nhãn well không được là tiếng Việt.
    func testEnglishEmptyVisualWellsHaveNoVietnamese() throws {
        launchApp(LaunchOptions(language: "en"))
        require(IDs.startCard("blank")).click()
        let newVisual = app.buttons["New visual"].firstMatch
        XCTAssertTrue(newVisual.waitUntilExists(Timeouts.ui), "Không thấy nút Ribbon \"New visual\"")
        newVisual.click()
        let texts = try mainWindowTexts(waitingFor: { $0.contains(where: { $0.caseInsensitiveCompare("Data") == .orderedSame || $0.caseInsensitiveCompare("Dữ liệu") == .orderedSame }) }, timeout: Timeouts.ui)
        XCTAssertTrue(texts.contains(where: { $0.caseInsensitiveCompare("Data") == .orderedSame || $0.caseInsensitiveCompare("Dữ liệu") == .orderedSame }),
                      "Không thấy nhãn well \"Data\" của visual mới (test chưa tới được ô cần kiểm). Chữ đang có: \(texts.prefix(60))")
        let vietnamese = texts.filter { Self.hasVietnamese($0) && !$0.hasPrefix("Untitled") }
        XCTAssertTrue(vietnamese.isEmpty, "Giao diện English nhưng còn chữ tiếng Việt: \(vietnamese)")
    }

    // MARK: Hỗ trợ

    /// Mọi nhãn/giá trị chữ đang hiện trong cửa sổ chính (không tính hộp Settings). Chờ tới khi `ready` thoả hoặc hết giờ.
    private func mainWindowTexts(waitingFor ready: @escaping ([String]) -> Bool, timeout: TimeInterval = Timeouts.ui) throws -> [String] {
        let window = require(IDs.windowMain)
        var texts: [String] = []
        _ = waitFor(timeout) {
            // Chụp cây trợ năng một lần rồi duyệt trong bộ nhớ: hỏi từng phần tử (`allElementsBoundByIndex`) mất hàng chục giây.
            guard let snapshot = try? window.snapshot() else { return false }
            texts = []
            Self.collect(snapshot, into: &texts)
            return ready(texts)
        }
        return texts
    }

    private static func collect(_ node: XCUIElementSnapshot, into texts: inout [String]) {
        for text in [node.label, node.value as? String ?? ""] where !text.isEmpty { texts.append(text) }
        for child in node.children { collect(child, into: &texts) }
    }

    private func assertNoForbidden(_ texts: [String], in screen: String) {
        for phrase in forbiddenEnglish {
            XCTAssertFalse(texts.contains(where: { $0.contains(phrase) }), "\(screen): còn chuỗi tiếng Anh \"\(phrase)\"")
        }
    }

    /// Có ký tự tiếng Việt đặc trưng (chữ có dấu thanh/mũ/móc hoặc `đ`).
    private static func hasVietnamese(_ s: String) -> Bool {
        s.contains(where: { "đĐ".contains($0) }) || (s.folding(options: .diacriticInsensitive, locale: nil) != s)
    }
}
