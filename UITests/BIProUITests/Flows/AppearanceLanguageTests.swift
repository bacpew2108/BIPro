import XCTest

/// Giao diện sáng/tối/hệ thống và ngôn ngữ Việt/Anh trong Settings: đổi ngay và bền qua lần mở sau
/// (Phase I, US4, T054). Mã ca `UI-SETTINGS-nnn`. Lỗi BUG-02/03/04 có ca riêng ở `Regression/`.
final class AppearanceLanguageTests: BIProTestCase {
    private var systemIsDark: Bool { UserDefaults.standard.string(forKey: "AppleInterfaceStyle") == "Dark" }

    /// Nhãn tab Home của Ribbon: "Home" (English) hoặc "Trang chủ" (Việt).
    private func homeTabLabel() -> String { element(IDs.ribbonTab("home")).label }

    private func openSettings() {
        app.typeKey(",", modifierFlags: .command)
        _ = require(IDs.settingsAppearance("system"))
    }

    /// UI-SETTINGS-001: Light, Dark, System đều áp dụng ngay khi hộp Settings còn mở.
    func testAppearanceAppliesImmediately() throws {
        let main = openBlankReport(LaunchOptions(appearance: "light"))
        XCTAssertFalse(Pixels.isDark(main), "Khởi động ở Light mà cửa sổ tối")
        openSettings()

        require(IDs.settingsAppearance("dark")).click()
        XCTAssertTrue(waitFor(Timeouts.quick) { Pixels.isDark(main) }, "Chọn Dark mà cửa sổ chính chưa tối sau \(Int(Timeouts.quick)) s")
        require(IDs.settingsAppearance("light")).click()
        XCTAssertTrue(waitFor(Timeouts.quick) { !Pixels.isDark(main) }, "Chọn Light mà cửa sổ chính chưa sáng")
        require(IDs.settingsAppearance("system")).click()
        XCTAssertTrue(waitFor(Timeouts.quick) { Pixels.isDark(main) == self.systemIsDark }, "Chọn System mà cửa sổ không theo hệ thống (\(systemIsDark ? "Dark" : "Light"))")
    }

    /// UI-SETTINGS-002: đổi ngôn ngữ Tiếng Việt ↔ English cập nhật Ribbon ngay.
    func testLanguageAppliesImmediately() throws {
        openBlankReport(LaunchOptions(language: "en"))
        XCTAssertEqual(homeTabLabel(), "Home")
        openSettings()
        require(IDs.settingsLanguage("vi")).click()
        XCTAssertTrue(waitFor(Timeouts.quick) { self.homeTabLabel() == "Trang chủ" }, "Chọn Tiếng Việt mà tab Home còn là \"\(homeTabLabel())\"")
        require(IDs.settingsLanguage("en")).click()
        XCTAssertTrue(waitFor(Timeouts.quick) { self.homeTabLabel() == "Home" }, "Chọn English mà tab Home còn là \"\(homeTabLabel())\"")
    }

    /// UI-SETTINGS-003: Dark + Tiếng Việt được nhớ sau khi thoát và mở lại app (cùng suite cài đặt).
    func testSettingsPersistAcrossRelaunch() throws {
        openBlankReport(LaunchOptions(language: "en", appearance: "light"))
        openSettings()
        require(IDs.settingsAppearance("dark")).click()
        require(IDs.settingsLanguage("vi")).click()
        XCTAssertTrue(waitFor(Timeouts.quick) { self.homeTabLabel() == "Trang chủ" })

        app.terminate()
        launchApp(LaunchOptions(seedSettings: false))           // không gieo lại: phải đọc từ cài đặt đã lưu
        require(IDs.startCard("blank")).click()
        let main = require(IDs.windowMain)
        XCTAssertTrue(waitFor(Timeouts.ui) { self.homeTabLabel() == "Trang chủ" }, "Sau khi mở lại, ngôn ngữ không được nhớ: \"\(homeTabLabel())\"")
        XCTAssertTrue(Pixels.isDark(main), "Sau khi mở lại, giao diện Dark không được nhớ")
    }
}
