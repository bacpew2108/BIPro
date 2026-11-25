# Tóm tắt 6 lỗi đã biết (T039, SC-003) — 2026-11-25

| Lỗi | Ca | Đỏ ở đâu | Cách sửa / trạng thái | Xanh |
|---|---|---|---|---|
| BUG-01 `Untitled.pbix` tạm trong Recent | `Bug01RecentTests` (+ `RecentFilesUntitledTests`) | mã hiện tại trước sửa: `bug01-red.txt` | `RecentFileEntry.merge` bỏ URL thuộc `UntitledDocuments`; `UntitledRecentGuard` không cho `NSDocumentController` ghi tài liệu tạm vào Open Recent | xanh |
| BUG-02 thẻ Add data không đổi ngôn ngữ lúc chạy | `Bug02Bug03LanguageTests.testSwitchingToVietnameseAtRuntime…` | mã trước sửa: `bug02-bug03-red.txt` | `AddDataPanel.tiles` từ `static let` (đóng băng) thành `static var` | xanh |
| BUG-03 "DỮ LIỆU" ở UI English | `…testEnglishEmptyVisualWellsHaveNoVietnamese` | `bug02-bug03-red.txt` | thêm `"Dữ liệu" → "Data"` ở `BuildWells.localizedWellLabel` | xanh |
| BUG-04 Light→System đổi ngay | `Bug04AppearanceSystemTests` | bản cũ `94fb75b`: `bug04-red.txt` | đã sửa ở `123d28a` | xanh |
| BUG-05 kéo di chuyển visual | `Bug05MoveTests` | bản cũ: `bug05-red.txt` | đã sửa ở `123d28a` | xanh |
| BUG-06 resize co nội dung trực tiếp | `Bug06LiveResizeTests` | bản cũ: `bug06-red.txt` | đã sửa ở `123d28a` | xanh |

Phát hiện thêm khi làm (xem `new-bugs.md`): NB-001 (app sập khi chọn biểu đồ thanh Nhom6), NB-002 (chuỗi `static let biN` khác). Cách chạy bản cũ: `old-app-run.md`.

Ghi chú hạ tầng: tham số `-bipro.language` truyền thẳng nằm trong argument domain nên đè giá trị đọc ra của mọi `UserDefaults`; launcher giờ gieo qua tiền tố `bipro.uitest.seed.` (`AppDefaults.seedPrefix`).
