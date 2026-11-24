import XCTest

/// Ca khói của khung `Support/` (Phase I): chứng minh `AppLauncher` + `BIProTestCase` mở được app.
final class SupportSmokeTests: BIProTestCase {
    func testLaunchesPackagedApp() throws {
        launchApp()
        let window = app.windows.firstMatch
        XCTAssertTrue(window.waitUntilExists(Timeouts.ui), "Không thấy cửa sổ đầu tiên")
        XCTAssertGreaterThan(window.buttons.count, 3)
    }
}
