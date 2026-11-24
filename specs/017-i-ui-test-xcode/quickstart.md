# Quickstart: chạy và kiểm Phase I

Hướng dẫn chạy được để chứng minh phase hoạt động. Chi tiết hợp đồng ở [`contracts/`](contracts/), thực thể ở [`data-model.md`](data-model.md).

## Điều kiện

- Xcode 26.3 đã chọn: `xcodebuild -version` in `Xcode 26.3`.
- `build/BI Pro.app` đã đóng gói (hoặc để `scripts/ui-test.sh` tự đóng gói).
- Báo cáo mẫu gốc: `~/Downloads/bipro-golden/Nhom6_work.pbix` (chỉ đọc). Thiếu thì các ca cần nó bị bỏ qua có thông báo.
- Máy mở khoá, không đụng chuột/bàn phím lúc chạy.

## 1. Build và test hiện có không đổi (US10)

```
swift build
swift test --no-parallel                 # vẫn ≥ 2553 test qua
zsh scripts/build-app.sh release
codesign --verify --deep --strict "build/BI Pro.app"
```

Kỳ vọng: giống trước khi thêm hạ tầng.

## 2. Chạy UI test (US1)

```
zsh scripts/ui-test.sh            # bộ khói (< 5 phút)
zsh scripts/ui-test.sh --full     # bộ đủ (< 45 phút), tự kiểm sổ phủ
```

Kỳ vọng: app tự mở rồi tự đóng; bảng tóm tắt qua/trượt/bỏ qua; mã thoát 0; `shasum ~/Library/Preferences/local.bipro.app.plist` không đổi.

Lặp 5 lần liên tiếp phải cho cùng kết quả (SC-002).

## 2b. Sổ phủ (US3)

```
zsh scripts/ui-coverage.sh check     # đạt: mọi lệnh/loại/phím trong mã đều có mục trong sổ (cho phép mục `pending`)
zsh scripts/ui-coverage.sh check --final   # chốt: cấm `pending`
zsh scripts/ui-coverage.sh report    # số mục phủ/vô hiệu/cách ly/miễn và danh sách chưa có ca
```

Thử trượt (SC-012): thêm tạm một mã `case` giả vào `RibbonCommandID`, chạy lại `check` → trượt và nêu tên mã; bỏ mã giả → đạt.

## 3. Chạy riêng một lỗi đã khoá (US2)

```
zsh scripts/ui-test.sh --only BIProUITests/Regression/Bug05MoveTests
```

Kỳ vọng: xanh trên bản hiện tại. Trên bản cũ (worktree `94fb75b`): đỏ, kèm ảnh chụp cửa sổ lúc trượt.

## 4. Luồng chính (US4)

```
zsh scripts/ui-test.sh --only BIProUITests/Flows
```

Kỳ vọng: 6 luồng (Khởi động, Backstage/Options/Cài đặt, lọc chéo, tích trường Data pane, Appearance + ngôn ngữ, DAX Query) mỗi luồng ít nhất một ca qua.

## 4b. Quét Ribbon, phím, visual, khu vực (US5–US8)

```
zsh scripts/ui-test.sh --group ribbon      # 117 nút Ribbon
zsh scripts/ui-test.sh --group shortcut    # mọi tổ hợp phím
zsh scripts/ui-test.sh --group visual      # 40 loại visual
zsh scripts/ui-test.sh --group model       # Model view, RLS…
```

Kỳ vọng: mỗi mục cho một dòng kết quả; nút bật mà không phản hồi báo thành lỗi, nút vô hiệu kiểm tooltip.

## 5. Đo hiệu năng (US9)

```
zsh scripts/ui-test.sh --perf --only BIProUITests/Performance
```

Kỳ vọng: số đo trung bình và lần chậm nhất của `drag-move` và `drag-resize`; so với `docs/ui-test/PERFORMANCE.md` không lệch quá gấp đôi. Đo sâu: làm theo mục "xctrace" trong tài liệu đó.

## 6. Kiểm cô lập (FR-005, SC-007)

```
shasum ~/Library/Preferences/local.bipro.app.plist > /tmp/before.txt
zsh scripts/ui-test.sh --only BIProUITests/Flows/AppearanceLanguageTests
shasum ~/Library/Preferences/local.bipro.app.plist | diff - /tmp/before.txt && echo "Không đổi"
```

## Dọn

- Ảnh và `xcresult` nằm ở `build/ui-test/` (không commit). `--keep` để giữ.
