# Kiểm Phase 1 (T004), 2026-11-24

- `xcodebuild -list -project UITests/BIProUITests.xcodeproj`: có target và scheme `BIProUITests`.
- `xcodebuild test ... -only SmokeTests`: `testLaunchesPackagedApp` qua (2,7 s); app tự đóng sau khi xong.
- `swift build`: đạt (SwiftPM bỏ qua thư mục `UITests/`).
- `swift test --no-parallel --filter "AppPreferences|SettingsOnboarding"`: qua.
- Băm `~/Library/Preferences/local.bipro.app.plist` trước/sau ca khói: không đổi.
