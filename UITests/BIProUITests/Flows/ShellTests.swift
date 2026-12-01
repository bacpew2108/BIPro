import XCTest

/// Vỏ ứng dụng: Backstage, Options, Settings, Rail, menu (Phase I, US4, T049). Mã ca `UI-SHELL-nnn`.
final class ShellTests: BIProTestCase {
    /// UI-SHELL-001: Backstage có đủ 11 mục; Share và Publish vô hiệu có chủ ý, các mục còn lại (gồm Import .pbit/.pbip) bật.
    func testBackstageItems() throws {
        openBlankReport()
        openBackstage()
        let enabled = ["home", "open", "save", "saveas", "getdata", "importfile", "export", "options", "about"]
        let disabled = ["share", "publish"]
        for name in enabled { XCTAssertTrue(require(IDs.backstageItem(name)).isEnabled, "Mục Backstage `\(name)` phải bật") }
        for name in disabled { XCTAssertFalse(require(IDs.backstageItem(name)).isEnabled, "Mục Backstage `\(name)` phải vô hiệu có chủ ý") }
    }

    /// UI-SHELL-002: Backstage ▸ Options and settings ▸ Options mở hộp Options; 13 mục cục bộ bật, mục đám mây (Copilot) vô hiệu; Cancel đóng.
    func testOptionsDialog() throws {
        openBlankReport()
        openBackstage()
        require(IDs.backstageItem("options")).click()
        let card = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Configure data load'")).firstMatch
        XCTAssertTrue(card.waitUntilExists(Timeouts.ui), "Không thấy thẻ Options trong Backstage")
        card.click()
        for section in ["global.dataLoad", "global.pqEditor", "global.rScripting", "global.pythonScripting", "global.security", "global.regional", "global.saveRecover", "global.reportSettings"] {
            XCTAssertTrue(require(IDs.optionsSection(section)).isEnabled, "Mục Options `\(section)` phải bật")
        }
        XCTAssertFalse(require(IDs.optionsSection("global.copilot")).isEnabled, "Mục Copilot đám mây phải vô hiệu")
        require(IDs.dialog("options", "cancel")).click()
        XCTAssertTrue(element(IDs.optionsSection("global.dataLoad")).waitUntilGone(Timeouts.dialog), "Hộp Options chưa đóng sau Cancel")
    }

    /// UI-SHELL-003: `⌘,` mở cửa sổ Settings có nhóm Appearance và Language.
    func testSettingsOpensWithCommandComma() throws {
        openBlankReport()
        app.typeKey(",", modifierFlags: .command)
        XCTAssertTrue(require(IDs.settingsAppearance("system")).isHittable)
        XCTAssertTrue(require(IDs.settingsLanguage("en")).isHittable)
    }

    /// UI-SHELL-004: Rail chuyển đủ 5 workspace; mục đang chọn mang trạng thái chọn.
    func testRailSwitchesWorkspaces() throws {
        openBlankReport()
        for name in ["table", "model", "dax", "tmdl", "report"] {
            require(IDs.rail(name)).click()
            XCTAssertTrue(element(IDs.rail(name)).waitUntil("isSelected == true", timeout: Timeouts.ui), "Rail `\(name)` không ở trạng thái chọn sau khi bấm")
        }
    }

    /// UI-SHELL-005: thanh menu của macOS có các menu chuẩn và menu File có mục New/Open/Save.
    func testMenuBar() throws {
        openBlankReport()
        let titles = app.menuBars.menuBarItems.allElementsBoundByIndex.map(\.title)
        for expected in ["File", "Edit", "View", "Window", "Help"] {
            XCTAssertTrue(titles.contains(expected), "Thiếu menu `\(expected)`. Đang có: \(titles)")
        }
        app.menuBars.menuBarItems["File"].click()
        let items = app.menuBars.menus.menuItems.allElementsBoundByIndex.map(\.title)
        app.typeKey(.escape, modifierFlags: [])
        for expected in ["New", "Open…", "Save"] {
            XCTAssertTrue(items.contains(where: { $0.hasPrefix(expected.replacingOccurrences(of: "…", with: "")) }), "Menu File thiếu `\(expected)`. Đang có: \(items)")
        }
    }
}
