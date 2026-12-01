# Quickstart: Kiểm thử Phase O (`BI Pro 0.4 Beta`)

## 1. Kiểm thử tự động

```sh
# 1. Biên dịch sạch (0 cảnh báo SwiftPM & Swift 6)
swift build

# 2. Chạy kiểm thử nhanh theo nhóm trong lúc phát triển
swift test --no-parallel --filter "PhaseO|HoverCoverageTests|AXIDContractTests|CoverageLedgerTests"

# 3. Chạy toàn bộ bộ kiểm thử dự án (~3.000+ ca) trước khi chốt 0.4 Beta
swift test --no-parallel

# 4. Chạy benchmark hiệu năng nặng
BIPRO_HEAVY=1 swift test --no-parallel --filter "Nhom6|Performance"

# 5. Kiểm tra sổ phủ UI (bắt buộc 0 pending)
python3 scripts/ui_coverage.py check --final --no-regen

# 6. Đóng gói bản dựng BI Pro.app 0.4 Beta (không tạo .dmg) & kiểm chữ ký
zsh scripts/build-app.sh release
codesign --verify --deep --strict "build/BI Pro.app"

# 7. XCUITest tổng hợp (chỉ chạy khi người dùng cho phép)
zsh scripts/ui-test.sh --group phaseo
```

---

## 2. Checklist kiểm tay trên macOS (`0.4 Beta`)

| # | Nhóm | Thao tác | Kết quả mong đợi |
|---|---|---|---|
| 1 | O1 | Start ▸ `Dùng dữ liệu mẫu` | Nạp bảng `Financials` (16 cột) + 3 measure mẫu; vẽ được biểu đồ ngay |
| 2 | O1 | Báo cáo trống ▸ bấm thẻ `SQL Server`; bấm nút Phone trên `PageTabs` | Mở hộp thoại SQL Server; `PageTabs` chuyển mượt Desktop ↔ Mobile `320×568` |
| 3 | O1 | Chèn `QnA`, `Scorecard`, `Narrative`, `Script visual`, sửa nội dung, đổi QnA → biểu đồ chuẩn, lưu & mở lại | Toàn bộ thay đổi được lưu & Undo được; QnA giữ đúng các trường sau khi chuyển loại |
| 4 | O1 | Power Query Editor ▸ `Transform ▸ Run Python script` / `Run R script` | Hỏi xác nhận tin cậy opt-in, chạy script trả bảng kết quả; 0 nút `disabled-by-design` |
| 5 | O2 | Mở `Options` | Tối thiểu 13/22 mục hoạt động (Python/R + kiểm tra phiên bản, PQ Editor, Security, AutoRecovery, Query Reduction, Regional, Report Settings) |
| 6 | O2 | TMDL View ▸ sửa 1 measure ▸ `Preview Diff` ▸ `Áp dụng`; bấm `New TMDL script` | Diff hiện đúng dòng `+`/`-`; tab script mới áp dụng `createOrReplace` thành công |
| 7 | O2 | Chọn slicer + filter ▸ tạo Bookmark (`suppressData = false`) ▸ đổi slicer ▸ kích hoạt Bookmark | Slicer & filter quay về đúng trạng thái đã chụp |
| 8 | O3 | Bật `SubTitle`, `Divider`, `Drop shadow`, `Padding`, `Invert axis`, `Zoom slider`, `Area shading`, `Matrix Compact/Outline/Tabular` | Mọi thuộc tính thay đổi hiển thị tức thời trên canvas |
| 9 | O3 | Rê chuột lên visual gắn Report Page Tooltip; đổi nền `AzureMapVisual` sang `Apple MapKit`; mở `.pbix` legacy và bấm *Nâng cấp sang PBIR* | Tooltip cập nhật DAX lọc sống mượt; MapKit hiển thị đúng vị trí lớp; tệp legacy nâng cấp sang PBIR giữ nguyên `DataModel` |
| 10 | O4 | `Save as .pbip` & mở lại; `Export/Import .pbit`; `Get Data ▸ OData Feed`; chuột phải visual ▸ `Xuất ra Excel (.xlsx)…` | `.pbip` mở nguyên vẹn; `.pbit` hỏi tham số & nạp lại; `.xlsx` mở sạch trong Numbers/Excel; About hiển thị **`0.4 Beta`** |

---

## 3. Cổng Power BI Desktop `2.160.1151.0` (VM)

Chuẩn bị 3 mẫu kiểm chứng vào thư mục tạm VM (chỉ điều khiển VM khi người dùng cho phép, cắt che tên tài khoản và dọn sạch sau buổi kiểm):
1. `PhaseO-Gate.pbix`: chứa Bookmark có `explorationState`, các visual cấu hình 31 thuộc tính Format Pane mới, và bản nâng cấp từ legacy `Report/Layout` → PBIR.
2. `PhaseO-Gate.pbit`: tệp mẫu xuất từ BI Pro (không chứa `DataModel`, có `DataModelSchema` + Parameter).
3. `PhaseO-Gate.pbip` (kèm thư mục `.Report` và `.SemanticModel`): dự án xuất từ BI Pro.

Kết quả đạt: cả 3 định dạng mở trên Power BI Desktop `2.160.1151.0` đạt **0 lỗi**; lưu bằng chứng vào `docs/phase-o-evidence/nhom4/`.
