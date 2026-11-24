import XCTest

/// Khởi động app và mở tài liệu (Phase I, US1, T024). Mã ca `UI-BOOT-nnn`.
final class BootTests: BIProTestCase {
    /// UI-BOOT-001: Màn hình Khởi động có đủ 6 thẻ; 2 thẻ vô hiệu có chủ ý (OneLake, dữ liệu mẫu), 4 thẻ bật.
    func testStartScreenShowsSixCards() throws {
        launchApp()
        let enabled = ["blank", "excel", "sql", "other"]
        let disabled = ["onelake", "sample"]
        for name in enabled {
            XCTAssertTrue(require(IDs.startCard(name)).isEnabled, "Thẻ `\(name)` phải bật")
        }
        for name in disabled {
            XCTAssertFalse(require(IDs.startCard(name)).isEnabled, "Thẻ `\(name)` phải vô hiệu có chủ ý")
        }
    }

    /// UI-BOOT-002: thẻ vô hiệu hiện tooltip giải thích khi rê chuột.
    func testDisabledCardsExplainWhy() throws {
        launchApp()
        let expectations: [(card: String, phrase: String)] = [("sample", "sample datasets"), ("onelake", "Microsoft Fabric")]
        for (card, phrase) in expectations {
            let tip = tooltip(of: require(IDs.startCard(card)))
            XCTAssertNotNil(tip, "Không thấy tooltip của thẻ `\(card)`")
            XCTAssertTrue(TooltipText.matches(tip ?? "", phrase), "Tooltip của `\(card)` là \"\(tip ?? "")\", mong đợi chứa \"\(phrase)\"")
        }
    }

    /// UI-BOOT-003: bấm Blank report → vào tài liệu mới chưa lưu ở Report workspace, trạng thái trống.
    func testBlankReportOpensEmptyReport() throws {
        launchApp()
        require(IDs.startCard("blank")).click()
        let window = app.windows.matching(NSPredicate(format: "title CONTAINS 'Untitled'")).firstMatch
        XCTAssertTrue(window.waitUntilExists(Timeouts.ui), "Không thấy cửa sổ tài liệu Untitled")
        XCTAssertTrue(app.staticTexts["Add data to your report"].waitUntilExists(Timeouts.ui), "Không thấy trạng thái trống của báo cáo mới")
    }

    /// UI-BOOT-004: mở bản sao Nhom6 bằng tham số dòng lệnh → cửa sổ đúng tên, báo cáo có nhiều visual.
    func testOpensFixtureFromLaunchArgument() throws {
        let file = try Fixtures.nhom6(in: launcher.workDir)
        launchApp(LaunchOptions(openFile: file))
        let window = app.windows.matching(NSPredicate(format: "title CONTAINS 'Nhom6'")).firstMatch
        XCTAssertTrue(window.waitUntilExists(Timeouts.load), "Không mở được Nhom6")
        let cards = window.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Card:'"))
        XCTAssertTrue(waitFor(Timeouts.load) { cards.count >= 4 }, "Trang đầu phải có ít nhất 4 thẻ KPI")
    }
}
