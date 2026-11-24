import CryptoKit
import XCTest

/// Cô lập cài đặt người dùng (Phase I, US1, T025, FR-005, SC-007). Mã ca `UI-BOOT-010`.
final class IsolationTests: BIProTestCase {
    private func sha(_ url: URL) -> String {
        guard let data = FileManager.default.contents(atPath: url.path) else { return "none" }
        return SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    /// UI-BOOT-010: đổi giao diện và ngôn ngữ trong Settings và mở một tài liệu; cài đặt thật và danh sách Recent
    /// hệ thống của người dùng không đổi, còn cài đặt đi vào suite cô lập.
    func testSettingsChangesStayInIsolatedSuite() throws {
        let home = AppLauncher.realHome
        let prefs = home.appendingPathComponent("Library/Preferences")
        let realPlist = prefs.appendingPathComponent("local.bipro.app.plist")
        let recents = home.appendingPathComponent(
            "Library/Application Support/com.apple.sharedfilelist/com.apple.LSSharedFileList.ApplicationRecentDocuments/local.bipro.app.sfl3")
        let plistBefore = sha(realPlist), recentsBefore = sha(recents)

        let file = try Fixtures.nhom6(in: launcher.workDir)
        launchApp(LaunchOptions(openFile: file))
        XCTAssertTrue(app.windows.matching(NSPredicate(format: "title CONTAINS 'Nhom6'")).firstMatch.waitUntilExists(Timeouts.load))

        app.typeKey(",", modifierFlags: .command)                       // Settings
        require(IDs.settingsWindow, timeout: Timeouts.dialog)
        require(IDs.settingsAppearance("dark")).click()
        require(IDs.settingsLanguage("vi")).click()
        XCTAssertTrue(app.staticTexts["Cài đặt"].waitUntilExists(Timeouts.quick) || app.staticTexts["Settings"].exists,
                      "Giao diện phải còn dựng được sau khi đổi ngôn ngữ")
        app.terminate()

        let suitePlist = prefs.appendingPathComponent("\(launcher.suiteName).plist")
        XCTAssertTrue(waitFor(Timeouts.dialog) { FileManager.default.fileExists(atPath: suitePlist.path) },
                      "Cài đặt phải nằm trong suite cô lập \(launcher.suiteName)")
        XCTAssertEqual(sha(realPlist), plistBefore, "Cài đặt thật của người dùng đã bị đổi")
        XCTAssertEqual(sha(recents), recentsBefore, "Danh sách Recent hệ thống của người dùng đã bị đổi")
    }
}
