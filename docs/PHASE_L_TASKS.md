# Phase L: Công việc chi tiết hoàn thiện Thanh Ribbon Chính

Phạm vi và hiện trạng ở [PHASE_L_RIBBON_PLAN.md](PHASE_L_RIBBON_PLAN.md).

## Tổng quan tiến độ

| Đợt | Trọng tâm | Mục xử lý | Trạng thái |
|---|---|---|---|
| **Đợt 1** | Dọn 25 mục đám mây/Help + Quick Wins & Editors | Gỡ 25 + mở 17 pending | ✅ Hoàn thành (2026-11-30) |
| **Đợt 2** | Tab Design: Trang & Chủ đề | 5 pending | ✅ Hoàn thành (2026-11-30) |
| **Đợt 3** | Buttons (8) + Shapes (20) + Optimize (3) + Sync Slicers (1) | 30 menu + 4 pending | ✅ Hoàn thành (2026-11-30) |
| **Đợt 4** | Data Groups, Parameters, Calculation Groups, Refresh tách rời | 4 pending + 2 menu | Chưa bắt đầu |
| **Đợt 5** | Sparkline, Visual Calc, 3 AI Visuals, Mobile Layout, Find Anomalies | 8 mục | Chưa bắt đầu |
| **Đợt 6** | Desktop Gate 2.160, XCUITest, `COVERAGE.tsv`, Release build | Kiểm chứng toàn bộ | Chưa bắt đầu |

---

## Đợt 1 — Dọn 25 mục đám mây/Help & Quick Wins (Gỡ 25 + Mở 17)

- [x] **L1-01 — Gỡ 25 mục đám mây / Windows / tab Help:**
  - Gỡ tab `.help` khỏi `RibbonCatalog.tabs(...)` trên cả 5 workspace; giữ **About BI Pro** và **Guided learning** trong menu ứng dụng macOS `BI Pro` (`App.swift`).
  - Gỡ 15 mục đám mây/web-link còn lại khỏi `Catalog+Home.swift`, `Catalog+Insert.swift`, `Catalog+Modeling.swift`, `Catalog+Design.swift`, `Catalog+Code.swift` (giữ lại `mobileLayout` và `findAnomalies` cho Đợt 5).
  - Cập nhật `RibbonCatalogTests`, `RibbonTabsTests`, `RibbonAvailabilityTests` và `docs/ui-test/COVERAGE.tsv`.
- [x] **L1-02 — Home `Recent sources`:**
  - Dùng chung danh sách `RecentQuerySource` (Phase K6-03) giữa `DocumentState` và `QueryEditorState` (lưu `AppPreferences`).
  - Nối popover `Recent sources` trên Ribbon Home để mở trực tiếp tệp/CSDL gần đây (kèm nút xoá lịch sử).
- [x] **L1-03 — View `Gridlines` & `Lock objects`:**
  - `Gridlines`: thêm `AppPreferences.shared.showGridlines`; vẽ lưới mờ trên `ReportCanvas` (chỉ hiển thị trong editor, không ảnh hưởng xuất PNG/PDF hay byte `.pbix`).
  - `Lock objects`: thêm cờ `lockObjects` trên `LayoutEditor`; chặn kéo/đổi cỡ/xoá visual trên canvas khi bật, hỗ trợ bật/tắt tức thời.
- [x] **L1-04 — Data / Drill `Switch to next level` & `Drill through`:**
  - `Switch to next level`: triển khai `interaction.switchToNextLevel(visual:spec:)` (chuyển sang cấp tiếp theo không nối nhãn cha, khác với `Expand next level`).
  - `Drill through`: popover liệt kê các trang đích drill-through hợp lệ cho visual/điểm đang chọn và điều hướng thẳng khi bấm.
- [x] **L1-05 — Table View `Copy` & Column Tools `Decimal places` + `Data type`:**
  - `tableHome`: nối `Copy` chép ô/hàng đang chọn trong `TableWorkspace` vào `NSPasteboard`; gỡ `Cut`/`Paste` khỏi `tableHome` (lưới bảng chỉ đọc).
  - `columnTools`: mở khóa `Decimal places` (`Auto`, `0`…`9` đồng bộ `formatString` qua `ColumnPatch`) và hoàn thiện dropdown `Data type` (đổi kiểu cột an toàn + hoàn tác).
- [x] **L1-06 — DAX Query & TMDL `Find`, `Replace`, `Command palette`, `Cut/Copy/Paste`, `TMDL Format`:**
  - Viết thanh `CodeFindReplaceBar` dùng chung cho `DAXQueryWorkspace` và `TMDLWorkspace` (`⌘F`, `⌥⌘F`, Find Next/Prev, Replace, Replace All, phân biệt hoa/thường).
  - Nối `Command palette` mở thẳng thanh tìm kiếm lệnh `⌘K`.
  - Nối `Cut`/`Copy`/`Paste` trên `tmdlHome` vào `NSTextView` TMDL.
  - Viết `TMDLFormatter` chuẩn hoá thụt lề tab, khoảng trắng và dòng trống chuẩn TMDL cho nút `Format`.
- [x] **Cổng Đợt 1:** `swift test` xanh (gồm test mới `Tests/BIProTests/PhaseL/PhaseLDot1Tests.swift` + `HoverCoverageTests` + `CoverageLedgerTests`).

---

## Đợt 2 — Hoàn thiện Tab Design: Trang & Chủ đề (5 mục)

- [x] **L2-01 — `Page size`:**
  - Popover chọn nhanh `16:9 (1280×720)`, `4:3 (960×720)`, `Letter (816×1056)`, `Tooltip (320×240)` và `Custom (W × H)`.
  - Cập nhật `page.width`, `page.height`, `displayOption` chuẩn PBIR + Undo/Redo.
- [x] **L2-02 — `Page background` & `Wallpaper`:**
  - Popover chỉnh màu (bảng màu theme + `ColorPicker`), thanh trượt độ trong suốt `0–100%`, chọn ảnh nền trang (`RegisteredResources` + Fit/Normal/Fill).
  - Đồng bộ 2 chiều với `FormatPane` và ghi chuẩn `objects.background` / `objects.outspace` trong `page.json`.
- [x] **L2-03 — `Customize theme`:**
  - Hộp thoại trực quan 4 mục: **Colors** (8 `dataColors`, nền, chữ, table accent), **Text** (font family, cỡ chữ General/Title/Card/Tab), **Visuals** (nền, viền, bo góc, bóng), **Page** (nền, wallpaper).
  - Áp dụng live lên báo cáo + Undo/Redo + ghi tệp JSON theme chuẩn PBIX.
- [x] **L2-04 — `Theme gallery`:**
  - Mở rộng `ThemeCatalog` lên 16+ chủ đề chuẩn Desktop ngoại tuyến + mục **Chủ đề của tôi** (lưu/áp/xoá cục bộ tại `Application Support`).
- [x] **Cổng Đợt 2:** Unit test round-trip PBIR `PageSize`/`Background`/`Wallpaper`/`CustomTheme` + kiểm mở `.pbix` không lỗi.

---

## Đợt 3 — Buttons (8), Shapes (20), Optimize (3) & Sync Slicers (1)

- [x] **L3-01 — Mở khóa đủ 8 nút preset trong `Buttons ▾`:**
  - `Right arrow`, `Reset`, `Back`, `Information`, `Help`, `Bookmark`, `Apply all slicers`, `Clear all slicers`.
  - Tạo `actionButton` với `icon.shapeType` + `visualLink.type` chuẩn PBIR 2.14.0.
  - Cài hành vi thực thi thật khi bấm nút (và `⌘+Click` trong chế độ Sửa): quay lại trang trước, kích hoạt bookmark, áp dụng/xoá toàn bộ slicer.
- [x] **L3-02 — Mở khóa đủ 20 hình khối trong `Shapes ▾`:**
  - Cài `ShapePathBuilder` cho đủ 5 hình chữ nhật bo/vát góc, 9 hình cơ bản (`pill`, `triangle`, `rightTriangle`, `parallelogram`, `trapezoid`, `pentagon`, `hexagon`, `octagon`, `heart`, `speechBubble`) và 6 mũi tên khối (`arrowRight/Left/Up/Down`, `pentagonArrow`, `chevronArrow`).
  - Hỗ trợ Fill, Border, Shadow, Rotation, Text nội tuyến và lưu `shape.tileShape` chuẩn PBIR.
- [x] **L3-03 — Tab `Optimize`: `Pause visuals`, `Apply all slicers button`, `Optimization presets`:**
  - `Pause visuals`: tạm dừng đánh giá DAX trên canvas, hiện banner `"Visuals are paused"` kèm nút **Refresh visuals** và **Resume**.
  - `Apply all slicers button`: chèn nút `ApplyAllSlicers`; khi trang có nút này, slicer gom thay đổi vào hàng đợi (`pendingSlicerState`) cho tới khi bấm nút áp dụng.
  - `Optimization presets`: 3 cấu hình (`Query reduction`, `Interactivity`, `Customize`) điều chỉnh cross-highlighting mặc định và cơ chế áp dụng slicer.
- [x] **L3-04 — Tab `View`: ngăn `Sync slicers`:**
  - Ngăn bên phải hiển thị bảng các trang với 2 cột checkbox **Đồng bộ (Sync)** / **Hiển thị (Visible)** + tên nhóm `syncGroup` cho slicer đang chọn.
  - Đồng bộ trạng thái lọc thật giữa các slicer cùng `syncGroup` xuyên trang và đọc/ghi `syncGroup` chuẩn PBIR.
- [x] **Cổng Đợt 3:** Unit test 23/23 shapes, 10/10 buttons, `PauseVisuals`, `ApplyAllSlicers`, `SyncSlicers` xuyên trang + `HoverCoverageTests`.

---

## Đợt 4 — Modeling Nâng Cao & Refresh Tách Rời (4 pending + 2 menu)

- [x] **L4-01 — `Data groups` / `Groups` (`columnTools` & `reportDataDrill`):**
  - Hộp thoại **Groups**: chế độ **List** (gom giá trị vào nhóm + `Include Other group`) và chế độ **Bin** (theo `Size of bins` hoặc `Number of bins` cho số/ngày).
  - Tạo cột nhóm trong mô hình (tương thích DAX Engine & TOM/T2) + Undo/Redo.
- [x] **L4-02 — `New parameter` (`reportModeling` — Numeric range & Fields):**
  - **Numeric range (What-if):** hộp thoại nhập Tên, Kiểu, Min, Max, Increment, Default, tuỳ chọn thêm slicer → tạo bảng `GENERATESERIES(...)` + measure `SELECTEDVALUE(...)` + slicer.
  - **Fields parameter:** hộp thoại chọn danh sách cột/measure → tạo bảng tham số `NAMEOF(...)` + hỗ trợ visual đổi trường động theo slicer.
- [x] **L4-03 — `Calculation group` (`modelHome`):**
  - Quản lý Calculation Group & Calculation Items (`Name`, `Ordinal`, `Expression`, `FormatStringExpression`) trong Model View.
  - Bổ sung `SELECTEDMEASURE()`, `SELECTEDMEASURENAME()`, `ISSELECTEDMEASURE()` vào `DAXEngine` và đọc/ghi `CalculationGroup` chuẩn TOM/TMDL/T2.
- [x] **L4-04 — `Refresh ▾` (`Schema` / `Data`):**
  - `Schema`: cập nhật lược đồ cột/kiểu mà không nạp lại dữ liệu toàn bảng.
  - `Data`: nạp lại dữ liệu cho bảng giữ nguyên lược đồ hiện có.
- [x] **Cổng Đợt 4:** Test DAX Engine cho `SELECTEDMEASURE` + Calculation Group, test What-if/Fields Parameter, test List/Bin Groups, test Refresh Schema/Data.

---

## Đợt 5 — Visuals Nâng Cao, Visual Calc, Mobile Layout & Find Anomalies (8 mục)

- [x] **L5-01 — `Add a sparkline` (`reportInsert`):**
  - Hộp thoại chọn Y-axis (trường + phép gộp) và X-axis (tối đa 5 sparkline/visual).
  - Vẽ đường/cột sparkline trực tiếp trong ô `Table` và `Matrix` (màu, điểm min/max/first/last) + lưu cấu hình PBIR.
- [x] **L5-02 — `New visual calculation` (`reportHome` & `reportModeling`):**
  - Thanh công thức Visual Calculation + bảng xem trước ma trận ngay trên visual đang chọn.
  - Cài các hàm cửa sổ chạy trên `DataView`: `RUNNINGSUM`, `MOVINGAVERAGE`, `PREVIOUS`, `NEXT`, `FIRST`, `LAST`, `INDEX`, `RANGE`, `COLLAPSE`, `EXPAND`, `ISATLEVEL`.
- [x] **L5-03 — `Decomposition tree` (`reportInsert`):**
  - Visual cây phân rã tương tác chọn chiều phân rã thủ công hoặc tự động (**High value / Low value**) theo từng cấp, hiển thị thanh tỷ lệ.
- [x] **L5-04 — `Narrative` / Smart narrative (`reportInsert`):**
  - Hộp văn bản động hỗ trợ chèn **Dynamic value** (biểu thức DAX đánh giá theo bộ lọc trang) + nút tự tạo tóm tắt thống kê (tổng, trung bình, đỉnh/đáy, biến động %).
- [x] **L5-05 — `Key influencers` (`reportInsert`):**
  - Phân tích thống kê ngoại tuyến (tương quan / tỷ lệ chênh lệch trung bình theo từng phân khúc cột giải thích) vẽ biểu đồ bong bóng yếu tố ảnh hưởng + biểu đồ cột phân khúc.
- [x] **L5-06 — `Mobile layout` (`reportView`):**
  - Chế độ canvas dọc `320×568` có lưới kéo thả + danh sách visual trên trang ở cột phải để sắp xếp riêng bố cục di động; lưu/đọc `mobileState` chuẩn PBIR độc lập với bố cục Desktop.
- [x] **L5-07 — `Find anomalies` (`reportDataDrill`):**
  - Phát hiện ngoại lai thống kê ngoại tuyến (Z-score / IQR) ngay trên `Line chart` kèm thanh trượt **Sensitivity (0–100%)**, vẽ dải kỳ vọng, đánh dấu điểm dị thường và mở bảng giải thích nguyên nhân khi bấm vào điểm bất thường.
- [x] **Cổng Đợt 5:** Test đơn vị cho Sparkline, Visual Calc window functions, 3 AI visuals, Mobile layout round-trip, Anomaly detector + kiểm hình ảnh Dark/Light Mode.

---

## Đợt 6 — Cổng Desktop 2.160, XCUITest & Đóng gói

- [x] **L6-01 — Cổng Power BI Desktop `2.160.1151.0`:** Xuất `.pbix` tổng hợp Đợt 1–5 và mở kiểm chứng trực tiếp trên Power BI Desktop `2.160.1151.0` (VM Windows 11) đạt **0 lỗi** (nâng cấp `MobileLayoutState` sang `page.annotations["BIPro_MobileState"]` chuẩn `page_2.1.0`; ảnh bằng chứng `docs/phase-l-evidence/dot6/desktop-2160-gate.png`).
- [x] **L6-02 — Bộ XCUITest `PhaseLRibbonTests` & `DisabledByDesignTests`:** Đã chạy trực tiếp trên bản release `build/BI Pro.app` đạt **11/11 QUA** (`PhaseLRibbonTests` **6/6** `UI-L-001`..`005` + `DisabledByDesignTests` **5/5** với 0 nút vô hiệu ở cả 5 workspace).
- [x] **L6-03 — Sổ phủ & chất lượng:** `python3 scripts/ui_coverage.py check --final --no-regen` đạt **480 mục, 0 pending**; unit tests Phase L/Ribbon/Hover/AXID/DAXEngine/PBIXKit QUA 100%.
- [x] **L6-04 — Đóng gói release:** `zsh scripts/build-app.sh release` + `codesign --verify --deep --strict "build/BI Pro.app"` + cập nhật `docs/STATE.md`.
