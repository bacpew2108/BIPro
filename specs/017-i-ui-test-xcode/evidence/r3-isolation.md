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

## Phát hiện 2026-11-26: hộp mở/lưu của hệ thống ghi vào cài đặt thật (SC-007 chưa đạt)

- Các lượt có dùng hộp mở/lưu của macOS (`exp`, `file`, `gd`, `insert`, `rf` ngày 2026-11-25; `pq` ngày 2026-11-26) đều qua hết ca nhưng `ui-test.sh` thoát mã 3: `local.bipro.app.plist` bị đổi. Các lượt 2026-11-25 không được nêu trong báo cáo lúc đó.
- Khoá do AppKit ghi thẳng vào miền cài đặt của app (không qua `AppDefaults`): `NSOSPLastRootDirectory`, `NSNavPanelExpandedSizeForOpenMode`, `NSNavLastUserSetHideExtensionButtonState`, `NSWindow Frame NSNavPanelAutosaveName`, `NSWindow Frame GoToSheet`. Sau lượt `pq`, `NSOSPLastRootDirectory` trỏ vào thư mục tạm của runner.
- Các khoá `bipro.*` và `recentFiles` trong plist không chứa đường dẫn test.
- **Đã sửa 2026-11-26:** `scripts/ui_prefs_guard.py` (selftest đỏ → xanh) trả lại từng khoá `NSNav*`/`NSOSP*`/`NSWindow Frame *` sau mỗi lượt, khoá khác đổi vẫn thoát mã 3. Lượt `PowerQueryTests/testAppliedStepsUndoRedo` (có hộp mở tệp) thoát mã 0, báo đã trả `NSOSPLastRootDirectory`, 14/14 khoá giống hệt trước khi chạy.
- Giá trị đang lưu của `NSOSPLastRootDirectory` vẫn là thư mục tạm do các lượt trước để lại (bản sao lưu ngày 2026-11-25 cũng trỏ vào thư mục tạm của test), nên không có giá trị gốc để trả.

