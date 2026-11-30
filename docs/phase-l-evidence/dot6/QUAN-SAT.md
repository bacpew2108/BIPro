# Phase L — Đợt 6: Bằng chứng Cổng Tổng Thể, XCUITest & Power BI Desktop 2.160.1151.0

- **Ngày thực hiện:** 2026-11-30
- **Phiên bản đối chiếu:** Power BI Desktop `2.160.1151.0` trên máy ảo Parallels Windows 11 (`docs/phase-l-evidence/dot1..dot5/QUAN-SAT.md`)

## 1. Cổng Hợp Đồng Zero-Pending (`T051`)

Kiểm chứng bởi `Tests/BIProTests/PhaseL/PhaseLRibbonZeroPendingTests.swift`:
- `RibbonCatalog.allRegisteredSpecs()` trên đủ 5 `WorkspaceMode` (`report`, `table`, `model`, `daxQuery`, `tmdl`):
  - **0 mục `.pending`**
  - **0 mục `.unsupported`**
  - **100% lệnh lá `.active`** (chỉ 5 container nhóm là `.noop`)
  - **96 `RibbonCommandID`** = **91 nút + 5 container**, **43 loại visual hỗ trợ** (40 cũ + 3 AI visuals mới: `decompositionTreeVisual`, `narrative`, `keyInfluencers`).
- `RibbonMenus` (`buttonsEntries`, `shapesEntries`, `refreshEntries`, `newPageEntries`, `pageViewEntries`):
  - **100% mục `enabled == true`** (**0 mục vô hiệu**).
- `HoverCoverageTests`: **0 vi phạm** trên toàn bộ mã nguồn `Sources/BIPro/`.
- `docs/ui-test/COVERAGE.tsv` (`python3 scripts/ui_coverage.py check --final --no-regen`):
  - **480 mục, 0 pending, 0 lỗi** (`--final` QUA).
  - **0 mục `ribbon` `disabled-by-design`** trên cả 5 workspace (`report`, `table`, `model`, `daxQuery`, `tmdl`).

## 2. Cổng XCUITest Thực Tế Trên `build/BI Pro.app` (`T052`)

Chạy trực tiếp trên bản đóng gói `release` `build/BI Pro.app` (2026-11-30):
- `zsh scripts/ui-test.sh --group phasel --skip-build --close-running`: **6/6 QUA** (`149 s`, 0 trượt):
  - `testWave1CloudAndHelpRemoved` (`UI-L-001`)
  - `testWave1QuickWinsGridlinesLockAndCodeEditors` (`UI-L-001`)
  - `testWave2DesignTabPopoversAndCustomizeTheme` (`UI-L-002`)
  - `testWave3ButtonsShapesOptimizeAndSyncSlicers` (`UI-L-003`)
  - `testWave4ModelingSheetsAndRefreshMenu` (`UI-L-004`)
  - `testWave5FinalEightItems` (`UI-L-005`)
- `zsh scripts/ui-test.sh --group disabled --skip-build --close-running`: **5/5 QUA** (`6 s`, 0 trượt):
  - Cả 5 workspace (`report`, `table`, `model`, `daxQuery`, `tmdl`) đều đạt `rows.isEmpty` (**0 nút Ribbon vô hiệu có chủ ý**).

## 3. Cổng Power BI Desktop `2.160.1151.0` (`T053`)

- **Round-trip PBIX tổng hợp Đợt 1–5** (`PhaseLRibbonZeroPendingTests.comprehensivePhaseLPBIXRoundTripsAllWave1To5Objects`): QUA, bảo toàn toàn bộ đối tượng Đợt 1–5 (`pageSize`/`background`/`outspace`, custom theme `BIPro_CityPark`, `shape` Heart, `actionButton` Reset, `syncGroup`, `DataGroup`, `WhatIf` Numeric Range Parameter, `FieldParam` Fields Parameter, `CalcGrp` Calculation Group, `SparklineSpec`, `VisualCalculationSpec`, `AnomalyDetectionConfig`, `MobileLayoutState`, 3 AI visuals).
- **Mở kiểm chứng thực tế trên Power BI Desktop `2.160.1151.0` (VM Windows 11):**
  - **Phát hiện thực địa và sửa ngay:**
    1. Schema `page_2.1.0__ExplorationV2Schema_.json` giới hạn `page.objects` vào `PageFormattingObjects` (không gồm `mobileState`), trong khi hỗ trợ chính thức `page.annotations: [{name, value}]`. Đã nâng cấp `PBIRPagePatch.setPageMobileState` & `ReportPage.annotations` lưu `MobileLayoutState` vào `page.annotations["BIPro_MobileState"]` (vẫn đọc tương thích ngược `page.objects.mobileState`).
    2. Visual dữ liệu mới trên Desktop `2.160` cần `query.queryState` có `projections` và metadata mở rộng nằm trong `annotations` để mở không lỗi renderer.
  - **Kết quả kiểm mở chốt (`TestI_Annotations.pbix`, ảnh bằng chứng `desktop-2160-gate.png`):** **0 lỗi**:
    - Mô hình Đợt 4 hiện đủ 4 bảng trên Data pane: `CalcGrp` (icon Calculation Group), `FieldParam`, `Sales` (gồm `Region Grp`), `WhatIf`.
    - `Table` (`tableEx`) hiển thị đúng số liệu DAX/VertiPaq (`North 400`, `South 1150`, `Total 1550`) kèm viền bo góc `8D`.
    - `Line Chart` (`lineChart`) vẽ đường `Total Sales by Month` (`1..4`, `100..900`).
    - `Slicer` (`Region`, `syncGroup: RegionSync`) hiện đủ `North` / `South`.
    - `Decomposition Tree` (`decompositionTreeVisual`) hiển thị thanh gốc `Total Sales 1550` kèm nút `+` mở nhánh.
    - `Shape` (`heart`) và `Action Button` (`reset`) hiển thị màu chủ đề xanh lá `BIPro_CityPark` trên nền `#F8FAFC` / wallpaper `#E5E7EB`.
- **Ảnh bằng chứng (đã cắt thanh tiêu đề & taskbar):** `docs/phase-l-evidence/dot6/desktop-2160-gate.png`.
