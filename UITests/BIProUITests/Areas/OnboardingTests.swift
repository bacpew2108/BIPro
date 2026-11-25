import XCTest

/// Welcome Guide: Enter chạy nút mặc định (Next rồi Get started) (Phase I, US8, T058). Mã ca: UI-ONB-001 (ledger: dialog onboarding).
final class OnboardingTests: BIProTestCase {
    /// UI-ONB-001: Enter qua từng bước (Next) cho tới bước cuối, Enter lần cuối (Get started) đóng hướng dẫn.
    func testEnterAdvancesThenFinishes() {
        openBlankReport()
        app.typeKey(",", modifierFlags: .command)
        let show = app.buttons["Show Welcome Guide"].firstMatch
        XCTAssertTrue(show.waitUntilExists(Timeouts.ui), "Không thấy nút Show Welcome Guide")
        show.click()
        let sheet = app.sheets.firstMatch
        XCTAssertTrue(sheet.waitUntilExists(Timeouts.dialog), "Welcome Guide không hiện")
        var presses = 0
        while sheet.exists && presses < 10 {
            app.typeKey(XCUIKeyboardKey.return.rawValue, modifierFlags: [])
            presses += 1
            _ = waitFor(Timeouts.quick) { !sheet.exists }
        }
        XCTAssertFalse(sheet.exists, "Enter \(presses) lần mà Welcome Guide vẫn chưa đóng")
        XCTAssertGreaterThanOrEqual(presses, 2, "Welcome Guide đóng ngay ở Enter đầu: Enter không đi từng bước (Next)")
    }
}
