# Quét Ribbon (Phase 9): nút bấm mà không thấy phản hồi (2026-11-25)

Bộ quét `Sweeps/RibbonSweepTests` bấm từng nút bật được và phân loại phản ứng nhìn thấy (hộp/menu/popover/cửa sổ/đổi ảnh/đổi số visual hoặc trang/đổi chữ trong trình soạn/đổi trạng thái chọn). 15 nút **không có phản ứng nhìn thấy**; sổ phủ ghi `quarantined` với lý do này. Mỗi nút cần người xem tay để phân biệt "lỗi thật" với "hiệu ứng vô hình":

| Nút | Workspace/tab | Nghi vấn |
|---|---|---|
| `copy` | report/home, tmdl/home | hiệu ứng vô hình (sao chép vào clipboard); có thể kiểm bằng `paste` bật sau đó |
| `newVisual` | report/home, report/insert | **đáng nghi**: ở lượt trước bấm thêm được visual (phân loại `ui-change`), lượt này `none`; có thể do trang trống chưa đủ khác ảnh hoặc bấm khi đang có menu mở |
| `enterData`, `excelWorkbook` | report/home, model/home | `enterData` mở hộp ở lượt đầu (`sheet`), lượt sau `none`: không ổn định; `excelWorkbook` mở hộp chọn tệp của hệ thống (không phải `sheet`) |
| `manageRelationships` | model/home | cần xem tay |
| `applyDrillFiltersTo`, `sendBackward` | report/format, report/dataDrill | `applyDrillFiltersTo` là ô chọn (field control); `sendBackward` cần ≥ 2 visual chồng nhau mới thấy khác biệt |
| `refreshVisuals` | report/optimize | làm mới xong quá nhanh, không đổi ảnh |
| `snapToGrid` | report/view | **đáng nghi**: nút bật/tắt mà trạng thái chọn không đổi sau khi bấm (`isOnState` đọc `AppPreferences` không quan sát được?) |
| `guidedLearning` | report/help | mở trình duyệt/liên kết ngoài |

Table view: đã quét được sau khi sửa NB-004 (lưới chỉ lộ dòng đang hiện); 10 nút `none` ở Table (ô nhập/dropdown `tableName`, `columnName`, `dataType`, `format`, `summarization`, `dataCategory`, `enterData`, `excelWorkbook`, `manageRelationships`) cần ca nhập liệu ở Phase 11. Cập nhật 2026-11-26: `tableName` không phải lỗi (gõ tên mới + Enter mở hộp xác nhận đổi tên, `RenameTests`, đã `covered`). `newMeasure`, `newColumn`, `newTable` (chuyển sang Table view) đánh dấu `flow`, kiểm bằng ca luồng riêng ở Phase 11.
Nút vô hiệu có chủ ý đã được quét ở trạng thái vô hiệu; kiểm tooltip đã làm (disabled-by-design).

## Kết quả kiểm hiệu ứng riêng (2026-11-26, T116)

Ca `Areas/RibbonEffectTests` (UI-RIB-EFF-report/arrange/table/model/tmdl) và UI-DRILL-003, UI-INS-010 kiểm đúng hiệu ứng của từng nút: **22/24 không phải lỗi**, chỉ là hiệu ứng mà bộ quét chung không nhận ra.

| Nút | Hiệu ứng đã kiểm | Vì sao bộ quét chung không thấy |
|---|---|---|
| `copy` (report, tmdl) | Paste bật / clipboard có chữ | hiệu ứng vô hình |
| `newVisual` (home, insert) | thêm một visual | lượt quét bấm khi đang có menu mở |
| `enterData`, `manageRelationships` (report, table, model) | mở hộp, Esc đóng | lượt quét không ổn định |
| `excelWorkbook` (report, table, model) | mở hộp chọn tệp của hệ thống | hộp hệ thống không phải `sheet` |
| `snapToGrid` | trạng thái chọn đổi (nghi vấn cũ không đúng) | trạng thái chọn đổi sau khi đọc |
| `sendBackward` | menu Send backward ▸ một bước hoàn tác | nút có menu thả |
| `applyDrillFiltersTo` (format, dataDrill) | menu Entire page / Selected visual | chỉ bật với visual có phân cấp |
| `columnName`, `format`, `summarization`, `dataCategory`, `dataType` (Column tools) | hộp xác nhận đổi tên / menu / tooltip chỉ đọc | mã `bipro.ribbon.cmd.*` của mục dạng ô chọn rơi vào biểu tượng đầu dòng, bộ quét bấm vào biểu tượng |

2 nút còn lại người dùng xem tay ngày 2026-11-26, hoạt động bình thường: `refreshVisuals` (xong quá nhanh, không đổi gì nhìn thấy), `guidedLearning` (mở liên kết ngoài app).
