# Plan: Phase L — Hoàn thiện Thanh Ribbon Chính

**Thư mục**: `specs/019-l-hoan-thien-ribbon` | **Ngày**: 2026-11-30 | **Spec**: [spec.md](spec.md)

## Tóm tắt

Hoàn thiện **100% thanh Ribbon chính** của BI Pro trên 5 chế độ làm việc (**Report, Table, Model, DAX Query, TMDL**) bằng cách trích xuất quy chuẩn từ Power BI Desktop `2.160.1151.0` qua **REA** (`C:\ProgramFiles\WindowsApps\Microsoft.MicrosoftPowerBIDesktop_2.160.1151.0_x64__8wekyb3d8bbwe`) rồi port trực tiếp sang native macOS (Swift 6 / SwiftUI / AppKit):

1. **Đợt 1 (US1)**: Gỡ 25 mục đám mây/Windows/tab Help (giữ About & Guided learning ở menu ứng dụng macOS); mở khóa 17 mục Quick Wins trên Home (`Recent sources`), View (`Gridlines`, `Lock objects`), Data/Drill (`Switch to next level`, `Drill through`), Table/Column (`Copy`, `Decimal places`, `Data type`), DAX Query & TMDL (`Find`, `Replace`, `Command palette`, `Cut/Copy/Paste`, `TMDL Format`).
2. **Đợt 2 (US2)**: Hoàn thiện 5 mục tab **Design** (`Page size`, `Page background`, `Wallpaper`, `Customize theme`, `Theme gallery` ≥ 16 chủ đề + Chủ đề của tôi) đồng bộ 2 chiều với `FormatPane` và lưu chuẩn PBIR.
3. **Đợt 3 (US3, US4)**: Mở khóa đủ 8 nút `Buttons ▾`, 20 hình khối `Shapes ▾`, toàn bộ 3 mục tab **Optimize** (`Pause visuals`, `Apply all slicers button`, `Optimization presets`) và ngăn **Sync slicers** xuyên trang.
4. **Đợt 4 (US5)**: Mở khóa Modeling nâng cao: `Data groups / Binning` (List + Bin), `New parameter` (What-if & Fields), `Calculation group` (`SELECTEDMEASURE()` trong `DAXEngine` + TOM/TMDL/T2) và `Refresh ▾` (`Schema` / `Data`).
5. **Đợt 5 (US6, US7)**: Mở khóa `Add a sparkline` (Table/Matrix), `New visual calculation` (hàm cửa sổ trên `DataView`), 3 visual phân tích ngoại tuyến (`Decomposition tree`, `Narrative`, `Key influencers`), `Mobile layout` (`320×568` + `mobileState`) và `Find anomalies` (Z-score/IQR trên Line Chart).
6. **Đợt 6**: Cổng Power BI Desktop `2.160.1151.0`, bộ XCUITest `RibbonCompletionTests`, `COVERAGE.tsv` 100%, đóng gói release & `codesign`.

Chi tiết quyết định kỹ thuật & chiến lược REA: [research.md](research.md) (R1–R12), [data-model.md](data-model.md), [contracts/ribbon-phase-l.md](contracts/ribbon-phase-l.md).

---

## Bối cảnh kỹ thuật

- **Ngôn ngữ**: Swift 6 / SwiftUI + AppKit + Swift Charts (+ `Accelerate` hệ thống nếu cần cho thống kê ngoại tuyến), macOS 15+ (Apple Silicon).
- **Phụ thuộc**: Không thêm thư viện hay package ngoài. Dùng `rea-agents` ngoại tuyến đã có sẵn cục bộ trên máy để phân tích nhị phân Desktop `2.160.1151.0` trích từ VM vào `build/l-out/rea/`.
- **Lưu trữ**: Định dạng tài liệu duy nhất `.pbix` (PBIR 2.14.0 cho Report/Page/Visual/Theme/SyncGroup/MobileState; TOM/ABF/TMDL tầng T2–T3 cho Data Groups, Parameters, Calculation Groups). Tuỳ chọn cục bộ (`showGridlines`, `RecentSourceStore`, chủ đề cá nhân) lưu ở `AppPreferences` / `Application Support`, không làm đổi byte `.pbix`.
- **Kiểm thử**: Swift Testing / XCTest (`swift test --no-parallel`), golden DAX nặng (`BIPRO_HEAVY=1`), XCUITest (`scripts/ui-test.sh`), sổ phủ `docs/ui-test/COVERAGE.tsv`, cổng mở tệp trên Power BI Desktop `2.160.1151.0`.
- **Đích**: Ứng dụng desktop macOS `build/BI Pro.app` ký sạch (`codesign --verify --deep --strict`).
- **Hiệu năng**: `Pause visuals` & `Apply all slicers` giảm truy vấn thừa trên mô hình lớn; `VisualCalculationEvaluator` & `AnomalyDetector` chạy O(N) trên `DataView` kết quả; `FittingVariants` giữ Ribbon không cuộn ngang ở mọi độ rộng.
- **Ràng buộc**: Màu nhấn chàm BI Pro `#5B4BDB` (Dark `#9A8EFF`); song ngữ Việt/Anh (`bi()`/`biN()`/`Bilingual`); Light/Dark Mode; `HoverCoverageTests` đạt 100%; mã `bipro.*` cũ giữ nguyên.

---

## Kiểm theo hiến pháp

| Nguyên tắc | Đánh giá |
|---|---|
| I. Quan sát Power BI trước | **Đạt**: Mỗi đợt bắt đầu bằng bước trích xuất **REA** từ Power BI Desktop `2.160.1151.0` (`C:\ProgramFiles\WindowsApps\Microsoft.MicrosoftPowerBIDesktop_2.160.1151.0_x64__8wekyb3d8bbwe`), ghi bằng chứng vào `docs/phase-l-evidence/dot<N>/QUAN-SAT.md` trước khi viết code. Chỗ chưa trích được đánh dấu `[SUY ĐOÁN]`. |
| II. Power BI là chuẩn cuối cùng (golden) | **Đạt**: Số liệu DAX (`SELECTEDMEASURE`, Calculation Group, What-if/Fields Parameter, Binning/Groups, Visual Calculations) đối chiếu golden Desktop 2.160 theo `docs/PHASE_B_PLAN.md §5.3`; tệp `.pbix` tổng hợp kiểm mở trực tiếp trên Desktop 2.160 (0 lỗi). |
| III. Native macOS, không thư viện ngoài | **Đạt**: 100% SwiftUI, AppKit, Swift Charts, Accelerate; không thêm dependency ngoài. |
| IV. Ranh giới dữ liệu và mạng | **Đạt**: Ngoại tuyến 100%; nhị phân Desktop trích từ VM chỉ để trong `build/l-out/rea/` (gitignored), không ghi vào `~/Downloads`, không lưu mật khẩu vào `RecentSourceStore`. |
| V. Hợp đồng trước, mỗi file một chủ | **Đạt**: Hợp đồng định nghĩa trước ở `contracts/ribbon-phase-l.md` và bảng sở hữu file bên dưới; triển khai tuần tự từng đợt (một phiên chính theo `constitution.md` v1.3.0). |
| Ràng buộc sản phẩm — Gỡ 25 mục AI/cloud/Help | **Cần ghi nhận sửa đổi Hiến pháp (v1.4.0)**: `constitution.md` v1.3.0 trước đây giữ nút AI/cloud ở trạng thái vô hiệu cho Phase H; người dùng đã duyệt rõ ngày 2026-11-30 gỡ 25 mục đám mây/Windows/tab Help (nhất quán với Phase K đã gỡ tab Help Power Query) để thanh Ribbon sạch 100% nút dùng được. |

### Complexity / Constitution Amendment Tracking

| Điểm lệch Hiến pháp | Lý do cần thiết | Phương án thay thế bị bác bỏ |
|---|---|---|
| Gỡ 25 nút đám mây/link ngoài & tab Help thay vì giữ xám | Yêu cầu trực tiếp của người dùng (2026-11-30) nhằm hoàn thiện trải nghiệm người dùng trên macOS ngoại tuyến, không còn 25 nút bấm không dùng được gây nhiễu thanh Ribbon | Giữ 25 nút xám (Phương án B) đã được người dùng từ chối khi chốt phạm vi spec |

---

## Cấu trúc dự án

### Tài liệu Phase L

```text
docs/
├── PHASE_L_RIBBON_PLAN.md           # Kế hoạch cấp trên
├── PHASE_L_TASKS.md                 # Danh sách công việc cấp trên
└── phase-l-evidence/                # Bằng chứng REA & cổng Desktop 2.160 theo từng đợt
    ├── dot1/  dot2/  dot3/  dot4/  dot5/  dot6/

specs/019-l-hoan-thien-ribbon/
├── spec.md                          # Đã duyệt cổng 1
├── plan.md                          # Tệp này (chờ duyệt cổng 2)
├── research.md                      # Quyết định R1–R12 & chiến lược REA
├── data-model.md                    # Thực thể dữ liệu cho 5 đợt
├── contracts/
│   └── ribbon-phase-l.md            # Hợp đồng Ribbon, AXID, API & PBIX
└── tasks.md                         # Tạo ở bước kế tiếp (cổng 3)
```

### Mã nguồn (phân bổ file theo 6 đợt)

| Đợt | User Stories | File chính sửa / thêm |
|---|---|---|
| **Đợt 1** | US1 (Dọn 25 mục + 17 Quick Wins) | `Shell/Ribbon/RibbonCatalog.swift`, `Catalog+Home.swift`, `Catalog+Insert.swift`, `Catalog+Modeling.swift`, `Catalog+Design.swift`, `Catalog+ViewOptimizeHelp.swift`, `Catalog+Table.swift`, `Catalog+Contextual.swift`, `Catalog+Code.swift`, `RibbonActions.swift`, `RibbonCommandID.swift`, `RibbonMenus.swift`, `RibbonItemViews.swift`, `App.swift`, `Settings/AppPreferences.swift`, `Query/RecentSourceStore.swift` (mới), `Query/CodeFindReplaceBar.swift` (mới), `Query/TMDLFormatter.swift` (mới), `Query/CodeEditor.swift`, `Query/PlainCodeEditor.swift`, `Query/QueryWorkspaces.swift`, `Report/ReportCanvas.swift`, `Report/ReportInteraction.swift`, `Report/Edit/LayoutEditor.swift`, `Table/TableWorkspace.swift`, `Table/ColumnFormatShortcut.swift`, `DocumentState+GetData.swift`, `DocumentState+Model.swift` |
| **Đợt 2** | US2 (Tab Design — 5 mục) | `Shell/Ribbon/DesignPopovers.swift` (mới), `Panes/CustomizeThemeSheet.swift` (mới), `Panes/ThemePickerPopover.swift`, `Report/ThemeCatalog.swift`, `Report/Edit/LayoutEditor+Format.swift`, `PBIXKit/Writing/PBIRPagePatch.swift`, `PBIXKit/Writing/PBIRResourcePatch.swift`, `DocumentState+Report.swift` |
| **Đợt 3** | US3 + US4 (8 Buttons, 20 Shapes, Optimize, Sync Slicers) | `Visuals/Format/ShapePathBuilder.swift` (mới), `PBIXKit/Writing/PBIRNewVisual.swift`, `PBIXKit/Writing/PBIRVisualPatch.swift`, `Report/LiveVisual.swift`, `Report/ReportCanvas.swift`, `Report/ReportInteraction.swift`, `Report/ReportWorkspace.swift`, `Panes/SyncSlicersPane.swift` (mới), `Shell/Ribbon/RibbonMenus.swift`, `Shell/Ribbon/RibbonItemViews.swift` |
| **Đợt 4** | US5 (Groups, Parameters, Calc Groups, Refresh) | `Panes/DataGroupsSheet.swift` (mới), `Panes/NewParameterSheet.swift` (mới), `Panes/CalculationGroupEditor.swift` (mới), `Model/ModelWorkspace.swift`, `Model/Edit/ModelEditor.swift`, `Model/Edit/ModelRuntime.swift`, `Visuals/Query/VisualDataLoader.swift`, `Query/RefreshCoordinator.swift`, `DAXEngine/Functions/` (`SELECTEDMEASURE*`), `DAXEngine/Engine.swift`, `PBIXKit/Writing/MetadataWriter.swift`, `PBIXKit/Writing/TableMetadataWriter.swift` |
| **Đợt 5** | US6 + US7 (Sparkline, Visual Calc, 3 AI Visuals, Mobile Layout, Find Anomalies) | `Panes/AddSparklineSheet.swift` (mới), `Visuals/Matrix/TableVisual.swift`, `Visuals/Matrix/MatrixVisual.swift`, `Visuals/Query/VisualCalculationEvaluator.swift` (mới), `Report/VisualCalcFocusView.swift` (mới), `Visuals/Charts/DecompositionTreeVisual.swift` (mới), `Visuals/Cards/NarrativeVisual.swift` (mới), `Visuals/Charts/KeyInfluencersVisual.swift` (mới), `Visuals/Charts/KeyInfluencerAnalyzer.swift` (mới), `Report/MobileLayoutCanvas.swift` (mới), `Visuals/Charts/AnomalyDetector.swift` (mới), `Visuals/Charts/CartesianChart.swift`, `Panes/AnalyticsPane.swift`, `PBIXKit/Writing/PBIRVisualPatch.swift` |
| **Đợt 6** | Kiểm chứng & Đóng gói | `Tests/BIProTests/PhaseL/*` (mới), `Tests/DAXEngineTests/*`, `UITests/BIProUITests/Areas/PhaseLRibbonTests.swift` (mới), `DesignSystem/AccessibilityID.swift`, `UITests/BIProUITests/Support/IDs.swift`, `docs/ui-test/COVERAGE.tsv`, `docs/STATE.md` |

---

## Rủi ro & Biện pháp giảm thiểu

| Rủi ro | Mức | Biện pháp xử lý |
|---|---|---|
| Schema PBIR/TOM khác Desktop 2.160 (23 shapes, 10 buttons, `syncGroup`, `CalculationGroup`, `mobileState`, `sparkline`) → Desktop báo lỗi khi mở `.pbix` | Cao | Trích **REA trực tiếp từ Desktop 2.160.1151.0** ở bước mở đầu mỗi đợt; chạy cổng mở `.pbix` trên Desktop 2.160 sau Đợt 2, Đợt 3, Đợt 4 và Đợt 6 |
| Gỡ 25 mục khỏi `RibbonCatalog` làm gãy các test cũ (`RibbonCatalogTests`, `RibbonTabsTests`, `RibbonAvailabilityTests`, `COVERAGE.tsv`) | Trung bình | Cập nhật đồng bộ bộ test hợp đồng Ribbon + `COVERAGE.tsv` ngay trong L1-01 và xác nhận `ui_coverage.py check --final` xanh |
| `SELECTEDMEASURE()` / Calculation Group thay đổi ngữ cảnh đánh giá trong `DAXEngine` có thể gây hồi quy 30+ golden DAX | Cao | Tách riêng `CalculationGroupContext` chỉ kích hoạt khi có Calculation Item trong filter context; bắt buộc chạy full `BIPRO_HEAVY=1` golden DAX sau Đợt 4 |
| Visual Calculations (`RUNNINGSUM`, `MOVINGAVERAGE`, `COLLAPSE`, `EXPAND`) dễ lệch kết quả trên ma trận phân cấp | Trung bình | Định nghĩa rõ ngữ nghĩa từng hàm theo REA Desktop 2.160, viết test bảng ma trận phân cấp nhiều cấp độc lập trên `VisualCalculationEvaluator` |
| 3 AI visuals ngoại tuyến (`Decomposition tree`, `Key influencers`, `Narrative`) và `Find anomalies` có thể chậm trên bảng > 100K dòng | Trung bình | Tính toán tổng hợp qua `DAXEngine`/`ColumnStore` theo nhóm cột rồi mới chạy thuật toán thống kê trên các phân khúc đã gom nhóm (O(số phân khúc)), chạy bất đồng bộ có huỷ `Task` |
