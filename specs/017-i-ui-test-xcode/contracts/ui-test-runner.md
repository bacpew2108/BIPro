# Hợp đồng: Lệnh chạy UI test (`scripts/ui-test.sh`)

## Cú pháp

```
zsh scripts/ui-test.sh [--smoke|--full|--audit] [--release|--debug] [--only <Lớp/hàm>] [--group <nhóm>] [--perf] [--keep] [--skip-build]
```

| Tuỳ chọn | Ý nghĩa |
|---|---|
| `--smoke` (mặc định) | Bộ khói: nền, 6 lỗi đã khoá, vài luồng chính, một mẫu mỗi vòng quét. Mục tiêu < 5 phút (SC-011). |
| `--full` | Bộ đủ: mọi ca trong sổ phủ trừ ca `quarantined`. Mục tiêu < 45 phút. Tự chạy `scripts/ui-coverage.sh check` trước và in `report` sau. Không gồm nhóm `perf` và `audit`. |
| `--audit` | Tầng kiểm toàn bộ (= `--group audit`): quét Ribbon, quét đủ 39 visual + 12 ô chưa hỗ trợ, nút vô hiệu có chủ ý (~75 phút). Chạy khi đổi Ribbon hoặc visual (quyết định 2026-11-26, SC-011). |
| `--group` | Chỉ một nhóm: `ribbon`, `shortcut`, `visual`, `model`, `table`, `getdata`, `pq`, `format`, `filter`, `export`… |
| `--release` (mặc định) | Đóng gói bản release bằng `scripts/build-app.sh release` nếu mã nguồn mới hơn `build/BI Pro.app`. |
| `--debug` | Dùng bản debug để vòng lặp nhanh hơn. |
| `--only` | Chạy một lớp hoặc một hàm (`-only-testing:`), ví dụ `BIProUITests/Regression/Bug05MoveTests`. |
| `--perf` | Chạy thêm nhóm `Performance/` (mặc định không chạy vì chậm và nhạy máy). |
| `--keep` | Giữ `build/ui-test/<runID>/` ngay cả khi qua. |
| `--skip-build` | Không đóng gói lại app (dùng bản có sẵn). |
| `--close-running` | Nếu đang có `BI Pro.app` chạy sẵn thì đóng nó có kiểm soát (thoát bình thường, rồi `terminate` nếu cần) thay vì dừng với mã 2. Không có cờ này thì dừng. |

## Trước khi chạy (kiểm tra bắt buộc, dừng với thông báo rõ nếu hỏng)

1. `xcodebuild -version` chạy được và Xcode đang được chọn.
2. Máy đang mở khoá và có màn hình; in cảnh báo "không đụng chuột/bàn phím trong lúc chạy".
3. Không còn tiến trình `BI Pro.app/Contents/MacOS/BIPro` chạy sẵn: hỏi bỏ qua bằng cờ riêng hoặc đóng có kiểm soát.
4. Ghi `SHA` của `~/Library/Preferences/local.bipro.app.plist` (nếu có).
5. Với `--full`: `scripts/ui-coverage.sh check --final` phải đạt, trượt thì dừng (mã 5).
6. Quyền Accessibility/Automation: nếu runner chưa có quyền (xcodebuild báo lỗi quyền hoặc test đầu tiên không điều khiển được app), dừng với mã 2 và hướng dẫn cấp quyền trong System Settings ▸ Privacy & Security; không báo "qua" im lặng.

## Chạy

```
xcodebuild test -project UITests/BIProUITests.xcodeproj -scheme BIProUITests \
  -destination 'platform=macOS' -parallel-testing-enabled NO \
  -derivedDataPath build/ui-test/dd -resultBundlePath build/ui-test/<runID>/result.xcresult
```

## Sau khi chạy

1. Kiểm không còn tiến trình `BIPro` (extension do hệ thống gọi không tính).
2. So cài đặt thật trước/sau bằng `scripts/ui_prefs_guard.py` (chụp ngay trước khi chạy). Khoá hộp thoại/cửa sổ do macOS ghi (`NSNav*`, `NSOSP*`, `NSWindow Frame *`) được trả lại từng khoá và nêu tên; khoá khác bị đổi → **thất bại** (SC-007), nêu tên khoá, không đụng vào. Bấm Ctrl+C giữa chừng cũng trả lại. Tự kiểm: `python3 scripts/ui_prefs_guard.py selftest`.
3. In bảng tóm tắt: số ca qua/trượt/bỏ qua; với `--full` chạy `zsh scripts/ui-coverage.sh report` rồi in tóm tắt sổ phủ (số mục phủ/vô hiệu/cách ly/miễn và danh sách chưa có ca); với ca trượt in tên phần tử không tìm thấy và đường dẫn ảnh chụp (SC-008).
4. Dọn `build/ui-test/<runID>/` trừ khi `--keep` hoặc có ca trượt.

## Mã thoát

| Mã | Nghĩa |
|---|---|
| 0 | Tất cả ca chạy mặc định qua (ca bỏ qua có lý do không tính là trượt) |
| 1 | Có ca trượt |
| 2 | Điều kiện đầu không đạt (không có Xcode, app đang chạy, thiếu quyền…) |
| 3 | Cài đặt thật của người dùng bị đổi |
| 4 | Còn tiến trình app sau khi chạy |
| 5 | Sổ phủ không khớp mã nguồn (`ui-coverage.sh check` trượt) |

## Không làm

- Không ghi đè file gốc ở `~/Downloads/bipro-golden/`.
- Không ghi ngoài `build/ui-test/` (và kết quả có chủ đích ở `specs/017-i-ui-test-xcode/evidence/`). Riêng tiến trình test (runner sandbox) chỉ ghi vào `NSTemporaryDirectory()`; script gom ảnh trượt về `build/ui-test/failures/<runID>/` qua dòng `BIPRO_ARTIFACT`.
- Không tải gì từ mạng, không cài gói.
