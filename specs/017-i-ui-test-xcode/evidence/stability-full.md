# Độ ổn định và thời gian chạy (T104, T105; SC-002, SC-007, SC-011)

Ngày 2026-11-26, Apple M1 Pro, macOS 15.6.1, Xcode 26.3, bản release. `python3 scripts/ui_coverage.py check --final` đạt trước khi chạy.

## Quyết định (người dùng chốt 2026-11-26)

`--full` gồm mọi ca trừ nhóm `perf` và tầng `audit`. Tầng `audit` (`--audit`: quét Ribbon, quét đủ 39 visual + 12 ô chưa hỗ trợ, nút vô hiệu có chủ ý) chạy riêng khi đổi Ribbon hoặc visual. SC-002 ("bộ chạy mặc định") kiểm bằng `--smoke` 5 lần liên tiếp; `--full` và `--audit` mỗi tầng chạy trọn.

## Rút thời gian

| Thay đổi | Tác dụng |
|---|---|
| Hàm chờ (`waitUntilExists`, `waitUntilGone`, `waitUntil`, `require`) kiểm điều kiện ngay một lần trước: `waitForExistence` và `XCTNSPredicateExpectation` chỉ kiểm lần đầu sau 1 s, nên phần tử có sẵn vẫn tốn 1 s mỗi lần | `--full` 49,4 → 28,5 phút; `--smoke` 285 → 194 s |
| Bug02/03 đọc chữ cửa sổ bằng `snapshot()` một lần thay vì hỏi từng phần tử | 3 ca: 118 → 20 s |
| Ca visual của bộ khói: 10 loại → 3 loại đại diện (slicer, combo, bảng); đủ 39 loại ở `--audit` | 222 → ~70 s |
| Lỗi đã biết không chờ đủ 60 s: Quick Measure mẫu hỏng (NB-007/008) chờ 20 s, JSON (NB-010) chờ 15 s | ~165 s |
| Tooltip: nghỉ 1 s ngoài cửa sổ, chụp lại tới khi có chữ, thử lại một lần nếu không hiện | sửa ca chập chờn lộ ra sau khi rút thời gian chờ |

## Kết quả

| Lượt | Thời gian | Qua | Trượt | Bỏ qua |
|---|---|---|---|---|
| `--full` lần 1 (trước khi rút) | 2965 s (49,4 phút) | 150 | 0 | 1 |
| `--full` lần 2 | 1711 s (28,5 phút) | 150 | 0 | 1 |
| `--smoke` lần 1 | 195 s | 22 | 0 | 0 |
| `--smoke` lần 2 | 194 s | 22 | 0 | 0 |
| `--smoke` lần 3 | 193 s | 22 | 0 | 0 |
| `--smoke` lần 4 | 194 s | 22 | 0 | 0 |
| `--smoke` lần 5 | 194 s | 22 | 0 | 0 |
| `--audit` lần 1 | 2435 s (40,6 phút) | 27 | 1 | 0 |
| `--smoke` sau khi sửa tooltip | 196 s | 22 | 0 | 0 |
| `--audit` lần 2 (sau khi sửa tooltip) | 2711 s (45,2 phút) | 28 | 0 | 0 |

Ca bỏ qua của `--full`: `DeliberateFailureTests` (ca cố ý trượt, tắt mặc định, SC-008).

`--audit` lần 1 trượt `VisualSweepTests.testUnsupportedSlotsAreDisabledWithTooltip` (tooltip đọc ra rỗng ở 2/12 ô). Nguyên nhân: sau khi rút thời gian chờ, bước "rời cửa sổ" và bước "tooltip xuất hiện" không còn ngẫu nhiên nghỉ 1 s, nên tooltip chưa đặt lại hoặc chưa vẽ xong. Sửa trong `Support/Tooltips.swift` (bảng trên); ca chạy lại 3/3 qua.

## SC-011

Đạt: bộ khói ~194 s (< 5 phút), bộ đủ 28,5 phút (< 45 phút).

## Cô lập (T105, SC-007)

- `ui-test.sh` chụp cài đặt thật `local.bipro.app` trước mỗi lượt và so sau lượt (`scripts/ui_prefs_guard.py`); mọi lượt trên thoát mã 0 (không khoá nào của người dùng bị đổi; chỉ khoá hộp thoại của macOS `NSOSPLastRootDirectory`, `NSWindow Frame …` được trả lại).
- Cài đặt thật sau các lượt: `bipro.appearance=light`, `bipro.language=en`.
- Danh sách Recent của app (`recentFiles`) không có tệp nào từ thư mục làm việc của test; các mục đang có đều từ trước Phase I. Kho Recent của hệ thống (`com.apple.LSSharedFileList…`) bị macOS chặn đọc (quyền riêng tư) nên không kiểm được bằng lệnh.
- Không còn tiến trình `BIPro` sau khi chạy (`ui-test.sh` thoát mã 4 nếu còn).
