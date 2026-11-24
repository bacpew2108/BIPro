import XCTest

/// "Về trạng thái chuẩn" giữa các mục của vòng quét (Phase I, D13): đóng hộp thoại/sheet, hoặc khởi động lại app sạch.
enum AppReset {
    /// Đóng mọi sheet/hộp thoại đang mở bằng Esc (tối đa 6 lần). Trả `true` nếu không còn sheet nào.
    @discardableResult
    static func returnToBaseline(_ app: XCUIApplication) -> Bool {
        for _ in 0..<6 {
            if app.sheets.count == 0 && app.dialogs.count == 0 { return true }
            app.typeKey(.escape, modifierFlags: [])
            _ = waitFor(Timeouts.quick) { app.sheets.count == 0 && app.dialogs.count == 0 }
        }
        return app.sheets.count == 0 && app.dialogs.count == 0
    }

    /// Đóng app rồi mở lại với cùng suite cài đặt (dùng sau lệnh phá trạng thái hoặc khi `returnToBaseline` không đủ).
    @discardableResult
    static func restartClean(_ launcher: AppLauncher, options: LaunchOptions = LaunchOptions()) -> XCUIApplication {
        launcher.app?.terminate()
        return launcher.launch(options)
    }
}
