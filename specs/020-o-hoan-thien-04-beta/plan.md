# Plan: Phase O — Hoàn thiện Toàn diện Ứng dụng (`0.4 Beta`)

**Thư mục**: `specs/020-o-hoan-thien-04-beta` | **Ngày**: 2026-11-30 | **Spec**: [spec.md](spec.md)

## Tóm tắt

Triển khai tuần tự 4 nhóm công việc (O1 → O2 → O3 → O4) nhằm gỡ sạch các tính năng cục bộ còn khóa, vẽ thực tế toàn bộ 31 thuộc tính Format Pane đang ở trạng thái `rendered: false`, nâng chiều sâu hiển thị cho 3 visual mới, bổ sung `.pbip`/`.pbit`/`OData.Feed`/`List.Generate`/`.xlsx` và hoàn thiện bản dựng **`BI Pro 0.4 Beta`** (`0.4.0`, bỏ phần `.dmg`):

1. **Nhóm 1 (O1 — US1, US2):** Mở khoá Phone tab ở `PageTabs`, mở khoá SQL Server tile ở `AddDataPanel`, nối đủ 4 callback lưu/chuyển đổi cho `Narrative`/`Scorecard`/`ScriptVisual`/`QnA`, nhúng `Financials Sample` (16 cột chuẩn Desktop), và mở khoá 2 nút Power Query cuối cùng (`Run R script` / `Run Python script` + `Python.Execute`/`R.Execute`).
2. **Nhóm 2 (O2 — US3, US4, US5):** Mở khoá `OptionsDialog` từ 4/22 → 13/22 mục + `AutoRecoveryManager`, thêm `TMDLDiffSheet` (LCS diff) & `New TMDL script` tab, hoàn thiện Bookmark khôi phục bộ lọc/slicer (`suppressData == false`), hỗ trợ tham số hoá `Value.NativeQuery` và đổi tên bảng tính toán trên thanh công thức.
3. **Nhóm 3 (O3 — US6, US7):** Vẽ thực tế 31 thuộc tính Format Pane (`VisualFrame`, `CartesianChart`, `MatrixVisual`, `actionButton`), nâng cấp `ReportPageTooltip` chạy DAX sống (debounce 120ms + LRU cache), bổ sung chế độ nền Apple `MapKit` cho `AzureMapVisual`, thêm Reference Labels & Mini Sparkline cho `CardVisual` v2, tạo `LegacyToPBIRConverter` nâng cấp `Report/Layout` → PBIR, và dọn `QueryToolbar.swift` + cảnh báo SwiftPM.
4. **Nhóm 4 (O4 — US8):** Hỗ trợ `.pbip` (folder) & `.pbit` (template), cài `ODataSource` (`OData.Feed`), `List.Generate`, `XLSXExporter` (OOXML thuần Swift), chạy cổng kiểm thử toàn diện (~3.000+ test, benchmark nặng, XCUITest, Desktop `2.160.1151.0` VM Gate) và đóng gói `build/BI Pro.app` bản **`0.4 Beta`** *(không tạo `.dmg`)*.

Chi tiết quyết định kỹ thuật & bằng chứng REA: [research.md](research.md) (R1–R14), [data-model.md](data-model.md), [contracts/phase-o-contracts.md](contracts/phase-o-contracts.md).

---

## Bối cảnh kỹ thuật

- **Ngôn ngữ & Framework**: Swift 6 (`swift-tools-version` hiện tại), SwiftUI, AppKit, Swift Charts, MapKit (Apple native cho nền tuỳ chọn của `AzureMapVisual`), CryptoKit, Foundation (`XMLParser`, `URLSession`, `Process`). macOS 15+ (Apple Silicon).
- **Phụ thuộc**: **0 thư viện ngoài**. Dùng lại `ZipWriter`/`ZipReader` nội bộ của `PBIXKit` cho `.pbit` và `.xlsx`, dùng lại hạ tầng `PBIR` và `TMDL` có sẵn cho `.pbip`.
- **Nguồn REA cục bộ**: Tận dụng tối đa bộ cache đã trích từ Power BI Desktop `2.160.1151.0` tại `build/l-out/rea/` và `build/visuals-rea/`. Chỉ trích bổ sung nhanh từ DLL/JS cục bộ cho `Python.Execute`/`R.Execute`, `explorationState`, `.pbip`/`.pbit`.
- **Kiểm thử**: `swift test --no-parallel`, benchmark `BIPRO_HEAVY=1`, `python3 scripts/ui_coverage.py check --final`, XCUITest (`zsh scripts/ui-test.sh`, chỉ chạy khi người dùng cho phép), cổng Power BI Desktop `2.160.1151.0` trên VM.
- **Đích đóng gói**: `build/BI Pro.app` + `PBIXQuickLook.appex` + `PBIXThumbnail.appex` phiên bản **`0.4 Beta`** (`0.4.0`), kiểm `codesign --verify --deep --strict`. **Không tạo `.dmg`.**
- **Ràng buộc giao diện**: Màu nhấn chàm BI Pro `#5B4BDB` (Dark `#9A8EFF`), song ngữ Việt/Anh (`bi()`/`biN()`), Light/Dark Mode, `HoverCoverageTests` 100%, mã trợ năng `bipro.*` không trùng lặp.

---

## Kiểm theo hiến pháp (`constitution.md` v1.4.0)

| Nguyên tắc | Đánh giá |
|---|---|
| I. Quan sát Power BI trước | **Đạt**: Đã đối chiếu REA sẵn cho `Financial Sample.xlsx` (16 cột), `OptionsDialog` templates và `reportThemeSchema.json` (31 props). Ba mục còn `[SUY ĐOÁN]` (`Python.Execute`/`R.Execute`, Bookmark `explorationState`, `.pbip`/`.pbit` manifest) đều có bước W0 trích REA ghi vào `docs/phase-o-evidence/nhom<N>/QUAN-SAT.md` trước khi viết code. |
| II. Power BI là chuẩn cuối cùng (golden) | **Đạt**: Không tạo đường tính DAX thứ hai (`ReportPageTooltip` chạy qua `DAXEngine`); tệp `.pbix`, `.pbit`, `.pbip` kiểm mở trực tiếp trên Power BI Desktop `2.160.1151.0` đạt 0 lỗi. |
| III. Native macOS, không thư viện ngoài | **Đạt**: 100% SwiftUI, AppKit, Swift Charts, MapKit, Foundation; `.xlsx` tự sinh OOXML ZIP bằng `ZipWriter` có sẵn. |
| IV. Ranh giới dữ liệu và mạng | **Đạt**: Toàn bộ unit test chạy ngoại tuyến (mock OData/HTTP cục bộ, không tải mạng); không ghi vào `~/Downloads`; `AutoRecovery`, `.pbit`, `.pbip` không ghi mật khẩu/token/CryptKey; mọi script R/Python yêu cầu opt-in rõ ràng. |
| V. Hợp đồng trước, mỗi file một chủ | **Đạt**: Hợp đồng chốt trước tại `contracts/phase-o-contracts.md` và phân khu sở hữu tệp tại `docs/phase-o-ownership.tsv`. Triển khai tuần tự từng nhóm O1 → O2 → O3 → O4. |
| Ràng buộc sản phẩm | **Đạt**: Giữ tên **BI Pro**, màu nhấn `#5B4BDB`, song ngữ Việt/Anh, không làm tính năng đám mây, đóng gói `0.4 Beta` không `.dmg`, không tự chạy XCUITest/VM/commit khi chưa được người dùng cho phép. |

---

## Cấu trúc dự án

### Tài liệu Phase O

```text
docs/
├── PHASE_O_COMPLETION_PLAN.md           # Kế hoạch cấp trên (0.4 Beta, không .dmg)
├── PHASE_O_TASKS.md                     # Tiến độ & đầu việc cấp trên
├── phase-o-ownership.tsv                # Phân khu sở hữu tệp (Constitution V)
└── phase-o-evidence/                    # Bằng chứng REA & cổng Desktop 2.160
    ├── nhom1/  nhom2/  nhom3/  nhom4/

specs/020-o-hoan-thien-04-beta/
├── spec.md                              # Đặc tả đầy đủ (US1–US8, FR-001..024, SC-001..008)
├── plan.md                              # Tệp này
├── research.md                          # Quyết định kỹ thuật R1–R14 & bằng chứng REA
├── data-model.md                        # Mô hình dữ liệu & schema 4 nhóm
├── contracts/
│   └── phase-o-contracts.md             # Hợp đồng Swift API, AXID, PBIR/PBIP/PBIT/M/XLSX
├── tasks.md                             # Danh sách task T001–T058 chi tiết theo TDD
├── quickstart.md                        # Lệnh test tự động & checklist kiểm tay
└── checklists/
    └── requirements.md                  # Checklist kiểm chất lượng đặc tả
```

### Phân bổ mã nguồn theo 4 Nhóm

| Nhóm | User Stories | Tệp chính sửa / thêm mới |
|---|---|---|
| **Nhóm 1 (O1)** | US1, US2 | `Report/ReportWorkspace.swift`, `Report/AddDataPanel.swift`, `Shell/StartScreen.swift`, `Report/ReportCanvas.swift`, `Report/LiveVisual.swift`, `Model/SampleDatasetBuilder.swift` *(mới)*, `MEngine/Functions/ScriptFunctions.swift` *(mới)*, `Query/Editor/Dialogs/RunScriptDialog.swift` *(mới)*, `Query/Editor/PQRibbonCatalog.swift`, `Query/Editor/QueryRibbonCommand*.swift` |
| **Nhóm 2 (O2)** | US3, US4, US5 | `Settings/AppPreferences.swift`, `Shell/OptionsDialog.swift`, `Shell/AutoRecoveryManager.swift` *(mới)*, `Query/TMDLDiffSheet.swift` *(mới)*, `Query/CodeActionBar.swift`, `Query/QueryWorkspaces.swift`, `PBIXKit/ReportBookmarks.swift`, `Report/ReportInteraction.swift`, `Report/ViewState.swift`, `Query/SourceFunctions.swift`, `Model/Edit/CalculatedEditor.swift` |
| **Nhóm 3 (O3)** | US6, US7 | `Report/Edit/FormatCatalog.swift`, `Report/ReportCanvas.swift`, `Visuals/Charts/CartesianChart.swift`, `Visuals/Matrix/MatrixVisual.swift`, `Visuals/ReportPageTooltip.swift`, `Visuals/Maps/AzureMapVisual.swift`, `Visuals/Cards/CardVisual.swift`, `PBIXKit/Writing/LegacyToPBIRConverter.swift` *(mới)*, `DocumentState.swift`, xoá `Query/QueryToolbar.swift`, `Package.swift` |
| **Nhóm 4 (O4)** | US8 | `PBIXKit/PBIP/PBIPReader.swift` & `PBIPWriter.swift` *(mới)*, `PBIXKit/PBIT/PBITReader.swift` & `PBITWriter.swift` *(mới)*, `Shell/BackstageView.swift`, `DocumentState.swift`, `Connectors/OData/ODataSource.swift` *(mới)*, `Connectors/ConnectorCatalog.swift`, `MEngine/Functions/ListGenerate.swift` *(mới)*, `Export/XLSXExporter.swift` *(mới)*, `scripts/build-app.sh` (`0.4.0`), `Tests/**/PhaseO/*`, `UITests/BIProUITests/Areas/PhaseOCompletionTests.swift`, `docs/ui-test/COVERAGE.tsv`, `docs/STATE.md` |

---

## Rủi ro & Biện pháp giảm thiểu

| Rủi ro | Mức | Biện pháp xử lý |
|---|---|---|
| Tham số hoá `Value.NativeQuery` làm vỡ truy vấn SQL có chuỗi chứa dấu `?` hoặc `$1` trong literal | Cao | Viết lexer SQL tối giản bỏ qua string literal (`'...'`), quoted identifier (`"..."`, `[...]`) và comment (`--`, `/* */`) trước khi thay thế/ràng buộc placeholder; ưu tiên bind parameter nguyên bản khi driver hỗ trợ (SQLite/Postgres). |
| Report Page Tooltip chạy DAX sống gây giật chuột trên mô hình lớn (Nhom6) | Cao | Bắt buộc debounce `120ms`, huỷ `Task` cũ ngay khi đổi điểm trỏ, cache LRU tối đa 32 điểm, giới hạn tối đa 4 visual trên trang Tooltip và hiển thị sẵn khung fallback tức thì. |
| Cấu trúc `.pbip` hoặc `.pbit` lệch nhỏ so với Power BI Desktop `2.160.1151.0` | Trung bình | Trích REA trực tiếp từ `desktop.export-pbip-dialog.min.js` và DLL cục bộ trước khi cài đặt O4-01; kiểm mở trực tiếp cả `.pbip` lẫn `.pbit` ở cổng VM Desktop `2.160`. |
| Mở khoá 2 nút R/Python trên PQ Ribbon làm gãy các test cũ đang kỳ vọng 2 nút disabled (`PhaseJPowerQueryTests`, `PQRibbonCatalogTests`, `COVERAGE.tsv`) | Thấp | Cập nhật đồng bộ `PQRibbonCatalogTests`, `PhaseJPowerQueryTests` và `COVERAGE.tsv` ngay trong O1-05. |
| Nâng cấp Legacy `Report/Layout` → PBIR gặp tệp thực tế có thuộc tính lạ | Trung bình | Không bao giờ ghi đè tệp gốc tự động; chuyển đổi trên bản nhớ trong phiên (cho phép `Save As`), giữ nguyên byte `DataModel` ABF, và kiểm round-trip trên nhiều mẫu `.pbix` legacy sẵn có. |
