# Đối chiếu đợt test GUI 2026-11-24 với ca XCUITest (T103, FR-013)

Nguồn: `build/gui-test/results.tsv` (32 dòng dữ liệu, không commit). Mỗi dòng có ca mới tương ứng hoặc lý do chưa chuyển.

| Dòng cũ | Kết quả cũ | Ca mới | Ghi chú |
|---|---|---|---|
| G0.01 Start Screen 6 thẻ, 2 thẻ vô hiệu có tooltip | PASS | UI-BOOT-001, UI-BOOT-002 | tooltip đọc bằng Vision |
| G0.02 Blank report → Untitled, trạng thái trống | PASS | UI-BOOT-003 | |
| G0.03 Backstage 11 mục, Save/Share vô hiệu | PASS | UI-SHELL-001 | |
| G0.04 Options mở được các mục | PASS | UI-SHELL-002 | |
| G0.05 Settings ⌘, Dark/Tiếng Việt đổi tức thì | PASS | UI-SHELL-003, UI-SETTINGS-001…003 | |
| BUG-01 Untitled.pbix tạm trong Recent | FAIL | UI-REG-001 | đỏ rồi sửa (Phase 4) |
| BUG-02 Tiếng Việt mà thẻ Add data tiếng Anh | FAIL | UI-REG-002 (2 ca) | đỏ rồi sửa |
| BUG-03 English mà nhãn well "DỮ LIỆU" | FAIL | UI-REG-003 | đỏ rồi sửa |
| OBS-01 menu View của macOS không có lệnh app | ghi nhận | UI-SHELL-005 (thanh menu chuẩn, File có New/Open/Save) | menu View riêng của app chưa có trong spec; không phải lỗi |
| OBS-02 nút Start Screen/Backstage thiếu nhãn AX | ghi nhận | mã `bipro.start.card.*`, `bipro.backstage.item.*` (UI-BOOT-001, UI-SHELL-001) | test tìm theo mã; nhãn đọc cho VoiceOver chưa kiểm (ngoài phạm vi, cần người dùng thử VoiceOver) |
| G1.01 mở Nhom6, trang D3 vẽ đủ | PASS | UI-BOOT-004 | |
| G1.02 bấm treemap lọc chéo, bấm lại bỏ lọc | PASS | UI-CANVAS-001, UI-CANVAS-002 | |
| G1.03 resize bằng tay nắm | PASS | UI-REG-006, UI-REG-007 | |
| G1.04 New visual tạo visual rỗng được chọn | PASS | UI-DATA-001, UI-RIB-report-home | |
| G1.05 kéo thân visual không dời | chưa rõ | UI-REG-005 | là BUG-05, đã sửa |
| G2.01 tích trường Data pane không thêm vào visual | chưa rõ | UI-DATA-001, UI-DATA-002 | không phải lỗi: Card chỉ nhận measure, từ chối cột kèm thông báo |
| OBS-03 dump cây AX báo cáo lớn ~60 s | ghi nhận | (bẫy ghi ở `research.md` R13/R14) | NB-004 (Table view) đã sửa; trang Nhom6 vẫn nặng, ca dùng truy vấn có điều kiện hoặc `snapshot()` |
| OBS-04 macOS khôi phục cửa sổ Untitled cũ | ghi nhận | cô lập phía app (`BIPRO_UITEST_SUITE`, UI-BOOT-010) | test mở app sạch mỗi ca |
| BUG-04 Light → System không đổi ngay | FAIL | UI-REG-004 | đỏ trên bản cũ, đã sửa (`123d28a`) |
| BUG-04b giả thuyết nguyên nhân | giả thuyết | UI-REG-004 | nguyên nhân thật ghi ở FIX-04 |
| BUG-05 không kéo di chuyển được | FAIL | UI-REG-005 | đã sửa |
| BUG-06 resize nội dung đứng im | FAIL | UI-REG-006 | đã sửa |
| BUG-07 kéo/resize lag | FAIL (hiệu năng) | UI-PERF-001, UI-PERF-002 | số đo nền ở `docs/ui-test/PERFORMANCE.md` |
| UX-01 con trỏ không đổi khi rê viền | đề xuất | không chuyển | XCUITest không đọc được con trỏ chuột (giới hạn đã biết trong spec) |
| FIX-05 sửa BUG-05 | đã sửa | UI-REG-005 | thay vòng `loop-move.sh` |
| UX-01b con trỏ 4 mũi tên / 8 hướng | chưa xác nhận | không chuyển | như UX-01; người dùng kiểm tay |
| BUG-06/07 ghost khi resize | chưa sửa | UI-REG-006, UI-PERF-002 | |
| FIX-06 resize live | đã sửa | UI-REG-006 | |
| FIX-07 mượt hơn khi kéo | đã sửa | UI-PERF-001, UI-PERF-002 | |
| UX-01c bỏ con trỏ 4 mũi tên | đã sửa | không chuyển | như UX-01 |
| OBS-05 vị trí cửa sổ đổi theo lần mở | ghi nhận | không cần | XCUITest tìm theo mã, không theo toạ độ màn hình |
| FIX-04 sửa BUG-04 | đã sửa | UI-REG-004 | |

Tổng: 32 dòng; 28 có ca mới; 4 không chuyển có lý do (3 dòng con trỏ chuột, OBS-05 không cần). Phần VoiceOver của OBS-02 ngoài phạm vi.
