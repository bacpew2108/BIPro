import XCTest

/// UI-REG-004 (BUG-04, sửa ở `123d28a`): chọn Light/Dark → System trong Settings phải đổi giao diện **ngay**,
/// khi hộp Settings còn mở (bản cũ chỉ đổi sau khi đóng hộp).
final class Bug04AppearanceSystemTests: BIProTestCase {
    func testSwitchingToSystemAppliesWhileSettingsIsOpen() throws {
        let systemIsDark = UserDefaults.standard.string(forKey: "AppleInterfaceStyle") == "Dark"
        // Bắt đầu ở giao diện NGƯỢC hệ thống để System phải đổi thật.
        launchApp(LaunchOptions(appearance: systemIsDark ? "light" : "dark"))
        // Tìm theo nhãn (không theo mã) để ca chạy được cả trên bản cũ chưa có mã định danh.
        // Màn hình Khởi động luôn sáng theo thiết kế nên không đo được: mở báo cáo trống rồi đo cửa sổ báo cáo.
        let blank = app.descendants(matching: .any).matching(NSPredicate(format: "label == 'Blank report'")).firstMatch
        XCTAssertTrue(blank.waitUntilExists(Timeouts.ui), "Không thấy thẻ Blank report")
        blank.click()
        let main = app.windows.matching(NSPredicate(format: "title CONTAINS 'Untitled'")).firstMatch
        XCTAssertTrue(main.waitUntilExists(Timeouts.ui), "Không mở được báo cáo trống")

        app.typeKey(",", modifierFlags: .command)
        let settings = app.windows["BI Pro Settings"]
        XCTAssertTrue(settings.waitUntilExists(Timeouts.dialog), "Không mở được Settings")
        // Hai nhóm đều có nút "System" (Appearance ở trên, Language ở dưới): lấy nút nằm cao nhất.
        let systemButtons = settings.descendants(matching: .any).matching(NSPredicate(format: "label == 'System'"))
        XCTAssertTrue(systemButtons.firstMatch.waitUntilExists(Timeouts.dialog), "Không thấy nút System")
        systemButtons.allElementsBoundByIndex.min { $0.frame.minY < $1.frame.minY }?.click()

        let applied = waitFor(Timeouts.quick) { Pixels.isDark(main) == systemIsDark }
        if !applied {
            let png = launcher.workDir.appendingPathComponent("bug04-main-window.png")
            try? main.screenshot().pngRepresentation.write(to: png)
            print("BIPRO_ARTIFACT \(png.path)")
        }
        XCTAssertTrue(applied, "Chọn System khi hệ thống là \(systemIsDark ? "Dark" : "Light") nhưng cửa sổ chính còn \(Pixels.isDark(main) ? "tối" : "sáng") sau \(Int(Timeouts.quick)) s (Settings vẫn mở)")
    }
}
