# R3 — cô lập cài đặt (T020), 2026-11-24

Ca thăm dò `IsolationProbeTests` (đã xoá): mở app đóng gói **sau khi có `AppDefaults`**, truyền `BIPRO_UITEST_SUITE`, mở Settings (`⌘,`), bấm Dark, thoát app.

```
PROBE R3 suiteName=bipro.uitest.2026-11-24T162111Z-76DE28 suitePlistExists=true realBefore=ea2eb79ae9b7 realAfter=ea2eb79ae9b7 equal=true
Test Case '-[BIProUITests.IsolationProbeTests testDarkGoesToSuiteNotRealPrefs]' passed (6.425 seconds).
```

- Cài đặt Dark đi vào `~/Library/Preferences/bipro.uitest.<runID>.plist` (suite cô lập).
- SHA-256 của `local.bipro.app.plist` thật trước/sau **bằng nhau**; `defaults read local.bipro.app bipro.appearance` vẫn `light`.
- Ràng buộc runner sandbox (xem `research.md` R13): runner chỉ ghi `NSTemporaryDirectory()`; vẫn đọc được plist thật bằng nhà thật, nên test tự kiểm được SC-007.
- Chưa kiểm phần Recent hệ thống (sfl3) trong ca này: làm ở T025/T034.
