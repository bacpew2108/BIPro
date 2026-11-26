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
