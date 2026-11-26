# Đo hiệu năng kéo di chuyển và đổi cỡ visual

Phase I, US9 (FR-009, SC-006). Số đo nền ghi ngày 2026-11-26.

## Điều kiện cố định

| Mục | Giá trị |
|---|---|
| Máy | Apple M1 Pro, 16 GB, macOS 15.6.1 |
| App | BI Pro 1.3.0, bản release (`zsh scripts/build-app.sh`) |
| Báo cáo | bản sao `Nhom6_work.pbix`, trang D3 · Chăm sóc KH |
| Visual | biểu đồ đường và cột nhóm (`lineClusteredColumnComboChart`) "Vấn đề nào gây 80% khiếu nại?", đang được chọn |
| Cửa sổ | 1600×1000 |
| Thao tác | di chuyển: kéo ±120×40 điểm; đổi cỡ: kéo góc dưới-phải ∓120×60 điểm; 500 điểm/giây; 6 lượt × 2 cú, bỏ lượt đầu (10 cú được tính) |
| Công cụ | XCUITest đang gắn vào app (xem "Đọc số đo") |

## Cách đo

```
zsh scripts/ui-test.sh --group perf --perf --keep
```

Hai ca (`UITests/BIProUITests/Performance/`) chỉ tạo thao tác. App phát signpost (`local.bipro.app`, `UITestPerf`); `ui-test.sh --perf` ghi luồng đó ra `build/ui-test/signposts-<giờ>.ndjson` và in bảng bằng `scripts/ui_perf_summary.py` (tự kiểm: `python3 scripts/ui_perf_summary.py selftest`). Đừng đụng chuột, bàn phím trong lúc đo.

| Signpost | Nghĩa |
|---|---|
| `visual.drag.frame` | từ lúc nhận sự kiện kéo tới khi main thread sắp nghỉ (đã bố cục, vẽ, commit). Sự kiện dồn liên tục thì nhiều sự kiện gộp một khoảng |
| `visual.drag.update` | riêng phần tính khung tạm của một sự kiện |
| `visual.redraw` | một lần dựng lại khung visual trên canvas (đánh dấu để xem trong Instruments) |

"Khung đầu / giữa / thả" là khoảng đầu, các khoảng giữa và khoảng cuối của mỗi cú kéo.

## Số đo nền (ms, `visual.drag.frame`)

| Kịch bản | Pha | Lần 1: trung bình / chậm nhất (n) | Lần 2: trung bình / chậm nhất (n) |
|---|---|---|---|
| Di chuyển | khung đầu | 65,9 / 88,7 (10) | 67,4 / 80,5 (10) |
| Di chuyển | khung giữa | 6,8 / 25,6 (86) | 7,4 / 26,4 (89) |
| Di chuyển | khung thả | 238,8 / 265,0 (10) | 235,2 / 262,0 (10) |
| Đổi cỡ | khung đầu | 11,1 / 14,7 (10) | 12,4 / 15,4 (10) |
| Đổi cỡ | khung giữa | 70,7 / 79,1 (3) | 47,6 / 79,7 (3) |
| Đổi cỡ | khung thả | 518,3 / 581,0 (10) | 514,7 / 569,2 (10) |

`visual.drag.update` ở khung giữa: di chuyển trung bình 0,06 ms, đổi cỡ 0,13–0,14 ms. Hai lần đo lệch nhiều nhất 1,5 lần (khung giữa khi đổi cỡ, mẫu nhỏ), đạt SC-006 (không quá 2 lần).

## Đọc số đo

- **Di chuyển:** trong lúc kéo mượt (khung giữa khoảng 7 ms). Bắt đầu kéo khựng khoảng 66 ms, thả chuột khựng khoảng 235 ms.
- **Đổi cỡ:** main thread gần như không nghỉ suốt cú kéo (10 cú chỉ có 3 khung giữa), nên khung cuối (khoảng 0,5 s) bao gần hết cú kéo: nội dung biểu đồ cập nhật rất thưa trong lúc kéo.
- **Số này cao hơn khi dùng tay không có công cụ trợ năng.** Lấy mẫu `sample` trong lúc đổi cỡ (lượt riêng, không tính vào số đo nền): 39% thời gian bận của main thread là phục vụ trợ năng (XCUITest đang đọc; VoiceOver cũng chịu phần này), 32% Swift Charts, 29% bố cục và vẽ SwiftUI. Dùng để so trước/sau trong cùng điều kiện, không coi là tốc độ người dùng thấy.
- `XCTOSSignpostMetric` không dùng: chỉ lấy khoảng đầu mỗi lượt và đã làm runner sập (`research.md` R7).

## Đo sâu bằng Instruments

Mở app tới đúng điều kiện trên (hoặc chạy ca đo ở một cửa sổ Terminal khác), rồi:

```
xcrun xctrace record --template 'Time Profiler' --attach BIPro --time-limit 12s --output build/ui-test/resize.trace
xcrun xctrace export --input build/ui-test/resize.trace \
  --xpath '/trace-toc/run[@number="1"]/data/table[@schema="time-profile"]' --output build/ui-test/resize-time-profile.xml
open build/ui-test/resize.trace
```

Hai lệnh `record` và `export` đã chạy thử trong lúc ca đổi cỡ đang chạy. Mẫu `SwiftUI` và `Animation Hitches` thay vào `--template` (có trong `xcrun xctrace list templates`, chưa chạy thử ở đây). Trong Instruments, thêm track `os_signpost` và lọc `local.bipro.app` để thấy ba signpost trên.
