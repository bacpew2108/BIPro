# Tasks: Phase L — Hoàn thiện Thanh Ribbon Chính

**Đầu vào**: `specs/019-l-hoan-thien-ribbon/` (`spec.md`, `plan.md`, `research.md` R1–R12, `data-model.md`, `contracts/ribbon-phase-l.md`), kế hoạch cấp trên `docs/PHASE_L_RIBBON_PLAN.md`.

**Test**: Có (`/tdd` theo `CLAUDE.md`): mỗi nhóm chức năng viết test đỏ trước, cài cho xanh; mỗi đợt bắt đầu bằng trích xuất **REA** từ Power BI Desktop `2.160.1151.0` (`C:\ProgramFiles\WindowsApps\Microsoft.MicrosoftPowerBIDesktop_2.160.1151.0_x64__8wekyb3d8bbwe`) ghi vào `docs/phase-l-evidence/dot<N>/QUAN-SAT.md`.

**Định dạng**: `- [ ] T### [P?] [US?] Mô tả kèm đường dẫn`. `[P]` = độc lập file, có thể chạy song song.

Đường dẫn gốc: `Sources/BIPro/`, `Sources/PBIXKit/`, `Sources/DAXEngine/`, `Tests/BIProTests/PhaseL/`, `Tests/PBIXKitTests/`, `Tests/DAXEngineTests/`, `UITests/BIProUITests/Areas/`.

---

## Phase 1: Setup & Hạ tầng REA

- [x] T001 Tạo thư mục `Tests/BIProTests/PhaseL/`, `docs/phase-l-evidence/dot1..dot6/`, và nhóm `phasel` trong `UITests/groups.txt`.
- [x] T002 [P] Tạo script trích xuất nhị phân REA `build/l-out/rea/copy_pbi_bins.ps1` (mẫu theo `build/k-out/dot2-rea/copy_dlls.ps1`) sao chép các DLL/tài nguyên cần thiết từ `C:\Program Files\WindowsApps\Microsoft.MicrosoftPowerBIDesktop_2.160.1151.0_x64__8wekyb3d8bbwe\bin` sang `build/l-out/rea/`.
- [x] T003 [P] Cập nhật mã trợ năng `bipro.*` theo `contracts/ribbon-phase-l.md` §2 vào `Sources/BIPro/DesignSystem/AccessibilityID.swift`, `UITests/BIProUITests/Support/IDs.swift` và `specs/017-i-ui-test-xcode/contracts/accessibility-identifiers.md` (giữ xanh `AXIDContractTests`).

**Mốc Setup**: Hạ tầng test, AXID và nguồn REA cục bộ sẵn sàng cho Đợt 1.

---

## Phase 2 (Đợt 1): US1 — Dọn 25 mục đám mây/Help & 17 mục Quick Wins (P1) 🎯 MVP

**Mục tiêu**: FR-001–FR-007. **Kiểm độc lập**: 5 workspace không còn tab Help / nút đám mây; dùng được ngay `Recent sources`, `Gridlines`, `Lock objects`, `Switch to next level`, `Drill through`, `Table Copy`, `Decimal places`, `Data type`, `DAX/TMDL Find-Replace-Format-CommandPalette`.

### W0 — Quan sát REA Đợt 1
- [x] T004 [US1] Chạy REA kiểm tra quy tắc thụt lề `TMDL`, hành vi `switchToNextLevel` vs `expandNextLevel`, và danh sách kiểu `Column tools ▸ Data type` trên Desktop `2.160.1151.0`; ghi bằng chứng vào `docs/phase-l-evidence/dot1/QUAN-SAT.md`.

### Test (đỏ trước)
- [x] T005 [P] [US1] Viết test đỏ `Tests/BIProTests/PhaseL/PhaseLDot1RibbonCleanupTests.swift`: `RibbonCatalog.tabs` không còn `.help`; không còn 25 `RibbonCommandID` đám mây/web-link và `Cut`/`Paste` của `tableHome`; mọi mục giữ lại đều có nhãn vi/en.
- [x] T006 [P] [US1] Viết test đỏ `Tests/BIProTests/PhaseL/PhaseLDot1QuickWinsTests.swift`:
  - `RecentSourceStore` lưu/khử trùng/xoá tối đa 15 nguồn và đồng bộ giữa Home và Power Query.
  - `AppPreferences.showGridlines` bật/tắt không đổi byte `.pbix`; `LayoutEditor.isObjectsLocked` chặn kéo/đổi cỡ/xoá visual.
  - `ReportInteraction.switchToNextLevel` chuyển cấp độc lập (không ghép nhãn cha).
  - `ColumnFormatShortcut` chuyển đổi 2 chiều `DecimalPlaces` (`Auto`, `0`…`9`).
  - `TMDLFormatter.format(_:)` chuẩn hoá tab thụt lề, dòng trống, giữ nguyên chuỗi đa dòng và biểu thức DAX sau `=` / ```` ``` ````.

### Cài đặt Đợt 1
- [x] T007 [US1] **L1-01 — Gỡ 25 mục đám mây / Windows / tab Help**:
  - Sửa `Sources/BIPro/Shell/Ribbon/RibbonCatalog.swift`, `Catalog+Home.swift`, `Catalog+Insert.swift`, `Catalog+Modeling.swift`, `Catalog+Design.swift`, `Catalog+ViewOptimizeHelp.swift`, `Catalog+Table.swift`, `Catalog+Code.swift`, `RibbonActions.swift`, `RibbonCommandID.swift`.
  - Giữ **About BI Pro** và **Guided learning** trong menu ứng dụng macOS `BI Pro` tại `Sources/BIPro/App.swift`.
  - Cập nhật `Tests/BIProTests/RibbonCatalogTests.swift`, `RibbonTabsTests.swift`, `RibbonAvailabilityTests.swift` và `docs/ui-test/COVERAGE.tsv`. T005 xanh.
- [x] T008 [P] [US1] **L1-02 — `Home ▸ Recent sources`**: tạo `Sources/BIPro/Query/RecentSourceStore.swift` (dùng chung cho `DocumentState+GetData.swift` và `QueryEditorState`); mở khóa popover `Recent sources` trong `Sources/BIPro/Shell/Ribbon/RibbonItemViews.swift` & `RibbonMenus.swift`.
- [x] T009 [P] [US1] **L1-03 — `View ▸ Gridlines` & `Lock objects`**:
  - Thêm `showGridlines` vào `Sources/BIPro/Settings/AppPreferences.swift` và vẽ lưới mờ trên `Sources/BIPro/Report/ReportCanvas.swift` (chỉ khi `editMode && !isExporting`).
  - Thêm `isObjectsLocked` vào `Sources/BIPro/Report/Edit/LayoutEditor.swift`, chặn kéo/đổi cỡ/xoá trên `Sources/BIPro/Report/Edit/EditCanvasOverlay.swift` & `RibbonActions.swift`.
- [x] T010 [P] [US1] **L1-04 — `Data / Drill ▸ Switch to next level` & `Drill through`**:
  - Triển khai `switchToNextLevel(visual:spec:)` trong `Sources/BIPro/Report/ReportInteraction.swift` & `RibbonActions.swift`.
  - Mở khóa menu động `Drill through` liệt kê các trang đích hợp lệ trong `Sources/BIPro/Shell/Ribbon/RibbonItemViews.swift` & `RibbonMenus.swift`.
- [x] T011 [P] [US1] **L1-05 — `Table Home ▸ Copy` & `Column tools ▸ Decimal places` + `Data type`**:
  - Nối `Copy` sao chép ô/hàng đang chọn trong `Sources/BIPro/Table/TableWorkspace.swift` & `RibbonActions.swift`.
  - Mở khóa điều khiển `Decimal places` (`Auto`, `0`…`9`) và dropdown `Data type` trong `Sources/BIPro/Shell/Ribbon/RibbonItemViews.swift`, `Sources/BIPro/Table/ColumnFormatShortcut.swift`, `Sources/BIPro/DocumentState+Model.swift` (hỗ trợ Undo).
- [x] T012 [US1] **L1-06 — `DAX Query` & `TMDL` (`Find`, `Replace`, `Command palette`, `Cut/Copy/Paste`, `TMDL Format`)**:
  - Tạo `Sources/BIPro/Query/CodeFindReplaceBar.swift` + `CodeFindReplaceState` và tích hợp vào `Sources/BIPro/Query/CodeEditor.swift`, `PlainCodeEditor.swift`, `QueryWorkspaces.swift` (`⌘F`, `⌥⌘F`).
  - Tạo `Sources/BIPro/Query/TMDLFormatter.swift` và nối `tmdlFormat`, `Cut`/`Copy`/`Paste` (TMDL), `commandPalette` (`⌘K`) trong `RibbonActions.swift`. T006 xanh.
- [x] T013 [US1] **Cổng Đợt 1**: Chạy `swift test --no-parallel` (gồm `PhaseLDot1*`, `HoverCoverageTests`, `RibbonBilingualTests`, `CoverageLedgerTests`), đảm bảo 0 lỗi.

**Mốc Đợt 1**: Thanh Ribbon sạch 25 mục đám mây/Help; 17 mục Quick Wins chạy thật và có test tự động.

---

## Phase 3 (Đợt 2): US2 — Hoàn thiện Tab Design: Trang & Chủ đề (P1)

**Mục tiêu**: FR-008, FR-009. **Kiểm độc lập**: Toàn bộ tab `Design` hoạt động trực tiếp từ Ribbon, đồng bộ 2 chiều với `FormatPane`, lưu/mở `.pbix` chuẩn PBIR.

### W0 — Quan sát REA Đợt 2
- [x] T014 [US2] Trích xuất bằng REA từ Desktop `2.160.1151.0`: preset `PageSize`, JSON `objects.background`/`objects.outspace`, bảng màu 16+ chủ đề dựng sẵn và schema `Theme` (`dataColors`, `textClasses`, `visualStyles`); ghi vào `docs/phase-l-evidence/dot2/QUAN-SAT.md`.

### Test (đỏ trước)
- [x] T015 [P] [US2] Viết test đỏ `Tests/PBIXKitTests/PhaseLDesignPBIRTests.swift`: round-trip PBIR cho `PageSizePreset` (`16:9`, `4:3`, `Letter`, `Tooltip`, `Custom`), `PageFillSpec` (`background`, `outspace`, transparency, image resource) và JSON `CustomThemeSpec`.
- [x] T016 [P] [US2] Viết test đỏ `Tests/BIProTests/PhaseL/PhaseLDot2DesignTests.swift`: đổi cỡ trang/nền/wallpaper/theme có Undo/Redo (`⌘Z`/`⇧⌘Z`), đồng bộ `FormatPane`, `ThemeCatalog` có ≥ 16 chủ đề ngoại tuyến + lưu/tải/xoá chủ đề người dùng cục bộ.

### Cài đặt Đợt 2
- [x] T017 [US2] **L2-01 — `Design ▸ Page size`**: mở rộng `Sources/PBIXKit/Writing/PBIRPagePatch.swift` & `Sources/BIPro/Report/Edit/LayoutEditor+Format.swift`; tạo popover chọn cỡ trang trong `Sources/BIPro/Shell/Ribbon/DesignPopovers.swift` (mới) và nối vào `Catalog+Design.swift` / `RibbonItemViews.swift`.
- [x] T018 [US2] **L2-02 — `Design ▸ Page background` & `Wallpaper`**: thêm popover chỉnh màu/độ trong suốt/ảnh nền trang & hình nền ngoài trong `Sources/BIPro/Shell/Ribbon/DesignPopovers.swift`, nối `PBIRPagePatch` + `PBIRResourcePatch` + đồng bộ `FormatPane`.
- [x] T019 [US2] **L2-03 — `Design ▸ Customize theme`**: tạo `Sources/BIPro/Panes/CustomizeThemeSheet.swift` (4 mục: Colors, Text, Visuals, Page; áp dụng live + Undo/Redo + xuất JSON theme vào `RegisteredResources`).
- [x] T020 [US2] **L2-04 — `Design ▸ Theme gallery`**: mở rộng `Sources/BIPro/Report/ThemeCatalog.swift` (≥ 16 chủ đề chuẩn Desktop + kho `~/Library/Application Support/BIPro/Themes/`) và cập nhật `Sources/BIPro/Panes/ThemePickerPopover.swift` + `Catalog+Design.swift`. T015, T016 xanh.
- [x] T021 [US2] **Cổng Đợt 2**: Chạy `swift test --no-parallel`, cập nhật `COVERAGE.tsv`, xuất tệp kiểm chứng Đợt 2 kiểm mở trên Power BI Desktop `2.160.1151.0` (0 lỗi schema).

---

## Phase 4 (Đợt 3): US3 & US4 — Buttons (8), Shapes (20), Tab Optimize (3) & Sync Slicers (1) (P1)

**Mục tiêu**: FR-010–FR-013. **Kiểm độc lập**: 100% mục trong `Buttons ▾`, `Shapes ▾`, tab `Optimize` và `View ▸ Sync slicers` bật và hoạt động thật.

### W0 — Quan sát REA Đợt 3
- [x] T022 [US3] [US4] Trích xuất bằng REA từ Desktop `2.160.1151.0`: 23 giá trị `shape.tileShape`, 10 cặp `icon.shapeType` + `visualLink.type` của `actionButton`, cấu trúc `syncGroup` của Sync Slicers, và hành vi `Pause visuals` / `ApplyAllSlicers` / `ClearAllSlicers`; ghi vào `docs/phase-l-evidence/dot3/QUAN-SAT.md`.

### Test (đỏ trước)
- [x] T023 [P] [US3] Viết test đỏ `Tests/PBIXKitTests/PhaseLShapesButtonsPBIRTests.swift`: `PBIRNewVisual` tạo đúng JSON PBIR cho đủ 23 `ShapeKind` và 10 `ActionButtonPreset`; đọc lại không mất `tileShape` / `visualLink`.
- [x] T024 [P] [US3] Viết test đỏ `Tests/BIProTests/PhaseL/PhaseLDot3ShapesButtonsTests.swift`: `ShapePathBuilder.path(for:in:)` sinh `Path` không rỗng trong khung chuẩn cho cả 23 hình; bấm nút `Back`, `Bookmark`, `ApplyAllSlicers`, `ClearAllSlicers` chạy đúng hành động.
- [x] T025 [P] [US4] Viết test đỏ `Tests/BIProTests/PhaseL/PhaseLDot3OptimizeSyncTests.swift`:
  - `Pause visuals` chặn đánh giá truy vấn mới, `Refresh visuals` làm mới 1 lần, `Resume` bật lại.
  - `Apply all slicers` giữ thay đổi slicer trong hàng đợi cho tới khi bấm nút áp dụng; `Clear all slicers` xoá sạch.
  - `SyncSlicers` đồng bộ bộ lọc giữa 2 trang cùng `syncGroup` và round-trip PBIR `syncGroup`.

### Cài đặt Đợt 3
- [x] T026 [US3] **L3-01 — 8 nút preset trong `Buttons ▾`**: cập nhật `Sources/PBIXKit/Writing/PBIRNewVisual.swift`, `Sources/BIPro/Shell/Ribbon/RibbonMenus.swift` (bật `enabled: true` đủ 10 nút), và cài thực thi hành động (`Back`, `Reset`, `Bookmark`, `ApplyAllSlicers`, `ClearAllSlicers`, `RightArrow`, `Information`, `Help`) trong `Sources/BIPro/Report/ReportCanvas.swift` & `ReportInteraction.swift`.
- [x] T027 [US3] **L3-02 — 20 hình khối trong `Shapes ▾`**: tạo `Sources/BIPro/Visuals/Format/ShapePathBuilder.swift` cho đủ 23 hình, nối vào `Sources/BIPro/Report/LiveVisual.swift`, `Sources/PBIXKit/Writing/PBIRNewVisual.swift`, và bật `enabled: true` cả 20 mục trong `Sources/BIPro/Shell/Ribbon/RibbonMenus.swift`. T023, T024 xanh.
- [x] T028 [US4] **L3-03 — Tab `Optimize` (`Pause visuals`, `Apply all slicers button`, `Optimization presets`)**:
  - Cài `isVisualsPaused` + banner `"Visuals đang tạm dừng"` (nút Làm mới / Tiếp tục) trong `Sources/BIPro/Report/ReportInteraction.swift`, `LiveVisual.swift`, `ReportWorkspace.swift`.
  - Cài hàng đợi `pendingSlicerFilters` cho trang có nút `ApplyAllSlicers` và popover 3 preset (`Query reduction`, `Interactivity`, `Customize`) trong `Sources/BIPro/Shell/Ribbon/Catalog+ViewOptimizeHelp.swift`, `RibbonMenus.swift`, `RibbonActions.swift`.
- [x] T029 [US4] **L3-04 — `View ▸ Sync slicers`**:
  - Tạo `Sources/BIPro/Panes/SyncSlicersPane.swift` (ma trận trang Đồng bộ / Hiển thị + tên nhóm `syncGroup`), gắn vào `Sources/BIPro/Report/ReportWorkspace.swift` & `RibbonActions.swift`.
  - Đọc/ghi `syncGroup` trong `Sources/PBIXKit/Writing/PBIRVisualPatch.swift` và lan truyền lọc xuyên trang trong `Sources/BIPro/Report/ReportInteraction.swift`. T025 xanh.
- [x] T030 [US3] [US4] **Cổng Đợt 3**: Chạy `swift test --no-parallel`, `HoverCoverageTests`, cập nhật `COVERAGE.tsv`, xuất `.pbix` kiểm mở trên Desktop `2.160.1151.0` (23 shapes + 10 buttons + sync slicers = 0 lỗi).

---

## Phase 5 (Đợt 4): US5 — Modeling Nâng Cao & Refresh Tách Rời (P2)

**Mục tiêu**: FR-014–FR-017. **Kiểm độc lập**: Tạo và đánh giá chuẩn golden cho Data Groups/Binning, What-if & Fields Parameters, Calculation Groups (`SELECTEDMEASURE()`), và chạy Refresh tách `Schema`/`Data`.

### W0 — Quan sát REA Đợt 4
- [ ] T031 [US5] Trích xuất bằng REA từ `Microsoft.AnalysisServices.Tabular.dll` & `Microsoft.PowerBI.Modeling.*.dll` (`2.160.1151.0`): schema TOM/TMDL của `groupingBehavior` / Data Groups, `PBI_ParameterMetadata` / `NAMEOF` cho Fields Parameter, và `CalculationGroup` + `CalculationItem` (`Ordinal`, `FormatStringExpression`, `SELECTEDMEASURE`); ghi vào `docs/phase-l-evidence/dot4/QUAN-SAT.md`.

### Test (đỏ trước)
- [ ] T032 [P] [US5] Viết test đỏ `Tests/DAXEngineTests/CalculationGroupDAXTests.swift`: `SELECTEDMEASURE()`, `SELECTEDMEASURENAME()`, `ISSELECTEDMEASURE(...)`, thứ tự ưu tiên `Precedence`, `FormatStringExpression`, và không hồi quy các truy vấn DAX thường.
- [ ] T033 [P] [US5] Viết test đỏ `Tests/BIProTests/PhaseL/PhaseLDot4ModelingTests.swift`:
  - Tạo Data Group kiểu `List` (gồm nhóm `Other`) và kiểu `Bin` (`binSize` / `binCount`), tính đúng giá trị cột và Undo được.
  - Tạo Numeric Range (What-if) Parameter sinh bảng `GENERATESERIES` + measure `SELECTEDVALUE` + slicer; tạo Fields Parameter (`NAMEOF`) đổi trường động trên `VisualDataLoader`.
  - Tạo/sửa/xoá Calculation Group + Calculation Item, round-trip lưu/mở T2 & TMDL.
  - `RefreshScope.schemaOnly` cập nhật lược đồ cột; `RefreshScope.dataOnly` nạp lại dữ liệu giữ nguyên lược đồ.

### Cài đặt Đợt 4
- [ ] T034 [US5] **L4-01 — `Data groups` / `Groups`**: tạo `Sources/BIPro/Panes/DataGroupsSheet.swift` (chế độ List + Bin), thêm `createDataGroup(_:)` trong `Sources/BIPro/Model/Edit/ModelEditor+PhaseL.swift` (mới), mở khóa `.dataGroups` (`Catalog+Table.swift`) và `.groups` (`Catalog+Contextual.swift`) trong `RibbonActions.swift`.
- [ ] T035 [US5] **L4-02 — `Modeling ▸ New parameter` (Numeric range & Fields)**:
  - Tạo `Sources/BIPro/Panes/NewParameterSheet.swift` (2 tab Numeric range / Fields).
  - Thêm `createModelParameter(_:)` trong `Sources/BIPro/Model/Edit/ModelEditor+PhaseL.swift` và giải mã trường động Fields Parameter trong `Sources/BIPro/Visuals/Query/VisualDataLoader.swift`.
  - Mở khóa `.newParameter` trong `Catalog+Modeling.swift` & `RibbonActions.swift`.
- [ ] T036 [US5] **L4-03 — `Model Home ▸ Calculation group`**:
  - Bổ sung `SELECTEDMEASURE()`, `SELECTEDMEASURENAME()`, `ISSELECTEDMEASURE()` và `CalculationGroupContext` vào `Sources/DAXEngine/`.
  - Bổ sung đọc/ghi `CalculationGroup` & `CalculationItem` vào `Sources/PBIXKit/Writing/MetadataWriter.swift`, `TableMetadataWriter.swift` và TMDL serializer.
  - Tạo `Sources/BIPro/Panes/CalculationGroupEditor.swift`, nối nút `.calculationGroup` trong `Catalog+Code.swift` / `ModelWorkspace.swift` / `RibbonActions.swift`. T032 xanh.
- [ ] T037 [US5] **L4-04 — `Refresh ▾` (`Schema` / `Data`)**: bổ sung `RefreshScope` vào `Sources/BIPro/Query/RefreshCoordinator.swift` & `DocumentState+Refresh.swift`, bật `enabled: true` cho `schemaOnly` và `dataOnly` trong `Sources/BIPro/Shell/Ribbon/RibbonMenus.swift`. T033 xanh.
- [ ] T038 [US5] **Cổng Đợt 4**: Chạy `swift test --no-parallel` + **bộ golden DAX nặng** (`BIPRO_HEAVY=1 swift test -c release ... --filter "Nhom6|ORA|VIS|V11BDAXGoldenTests|CalculationGroupDAXTests"`), cập nhật `COVERAGE.tsv`, kiểm mở `.pbix` Đợt 4 trên Desktop `2.160.1151.0`.

---

## Phase 6 (Đợt 5): US6 & US7 — Sparkline, Visual Calc, 3 AI Visuals, Mobile Layout & Find Anomalies (P2)

**Mục tiêu**: FR-018–FR-022. **Kiểm độc lập**: Hoàn thiện toàn bộ 8 mục cuối cùng của thanh Ribbon, chạy 100% ngoại tuyến bằng Swift thuần.

### W0 — Quan sát REA Đợt 5
- [ ] T039 [US6] [US7] Trích xuất bằng REA từ Desktop `2.160.1151.0`: schema PBIR của `sparkline`, chữ ký hàm cửa sổ Visual Calculations, schema `decompositionTreeVisual` / `narrative` / `keyExplainerVisual`, `mobileState` (Mobile layout), và `anomalies` object trên Line Chart; ghi vào `docs/phase-l-evidence/dot5/QUAN-SAT.md`.

### Test (đỏ trước)
- [ ] T040 [P] [US6] Viết test đỏ `Tests/BIProTests/PhaseL/PhaseLDot5SparklineVisualCalcTests.swift`:
  - `SparklineSpec` giới hạn tối đa 5 sparkline/visual, round-trip PBIR và trích đúng chuỗi điểm theo hàng.
  - `VisualCalculationEvaluator` tính chính xác toàn bộ 11 hàm cửa sổ (`RUNNINGSUM`, `MOVINGAVERAGE`, `PREVIOUS`, `NEXT`, `FIRST`, `LAST`, `INDEX`, `RANGE`, `COLLAPSE`, `EXPAND`, `ISATLEVEL`) kể cả giá trị `BLANK` và ma trận phân cấp.
- [ ] T041 [P] [US6] Viết test đỏ `Tests/BIProTests/PhaseL/PhaseLDot5AnalyticalVisualsTests.swift`:
  - `DecompositionTreeState` xếp hạng đúng `High value` / `Low value` và mở nhánh nhiều cấp.
  - `Narrative` đánh giá đúng `Dynamic value` theo ngữ cảnh lọc và sinh tóm tắt song ngữ.
  - `KeyInfluencerAnalyzer` phát hiện chính xác yếu tố làm tăng/giảm mạnh nhất trên dữ liệu tổng hợp có phân phối biết trước.
- [ ] T042 [P] [US7] Viết test đỏ `Tests/BIProTests/PhaseL/PhaseLDot5MobileAndAnomaliesTests.swift`:
  - `MobileLayoutState` kéo thả/đổi cỡ độc lập không thay đổi toạ độ Desktop và round-trip PBIR `mobileState`.
  - `AnomalyDetector` phát hiện chính xác điểm dị thường khi `sensitivity` thay đổi, xử lý an toàn chuỗi ngắn (`< 4` điểm) và chuỗi phẳng (độ lệch chuẩn `= 0`, không `NaN`/`Inf`).

### Cài đặt Đợt 5
- [ ] T043 [US6] **L5-01 — `Insert ▸ Add a sparkline`**: tạo `Sources/BIPro/Panes/AddSparklineSheet.swift`, tích hợp vẽ mini line/column sparkline trong `Sources/BIPro/Visuals/Matrix/TableVisual.swift` & `MatrixVisual.swift`, lưu PBIR và mở khóa `.addSparkline` trong `Catalog+Insert.swift` & `RibbonActions.swift`.
- [ ] T044 [US6] **L5-02 — `New visual calculation` (Home & Modeling)**: tạo `Sources/BIPro/Visuals/Query/VisualCalculationEvaluator.swift` và `Sources/BIPro/Report/VisualCalcFocusView.swift` (chế độ chia đôi visual + thanh công thức + ma trận kiểm tra), mở khóa `.newVisualCalculation` trong `Catalog+Home.swift`, `Catalog+Modeling.swift` & `RibbonActions.swift`. T040 xanh.
- [ ] T045 [P] [US6] **L5-03 — `Insert ▸ Decomposition tree`**: tạo `Sources/BIPro/Visuals/Charts/DecompositionTreeVisual.swift`, đăng ký loại visual trong `VisualTypes.swift`, `VisualCatalog.swift`, `PBIRNewVisual.swift`, `LiveVisual.swift`, mở khóa `.decompositionTree`.
- [ ] T046 [P] [US6] **L5-04 — `Insert ▸ Narrative`**: tạo `Sources/BIPro/Visuals/Cards/NarrativeVisual.swift` (tự sinh tóm tắt thống kê + chèn Dynamic value DAX), đăng ký trong `VisualTypes.swift`, `LiveVisual.swift`, mở khóa `.narrative`.
- [ ] T047 [P] [US6] **L5-05 — `Insert ▸ Key influencers`**: tạo `Sources/BIPro/Visuals/Charts/KeyInfluencerAnalyzer.swift` và `KeyInfluencersVisual.swift` (biểu đồ bong bóng ảnh hưởng + biểu đồ cột phân khúc), đăng ký trong `VisualTypes.swift`, `LiveVisual.swift`, mở khóa `.keyInfluencers`. T041 xanh.
- [ ] T048 [P] [US7] **L5-06 — `View ▸ Mobile layout`**: tạo `Sources/BIPro/Report/MobileLayoutCanvas.swift` (khung `320×568` có lưới kéo thả + danh sách visual bên phải), lưu/đọc `mobileState` qua `Sources/PBIXKit/Writing/PBIRPagePatch.swift` & `PBIRVisualPatch.swift`, mở khóa `.mobileLayout` trong `Catalog+ViewOptimizeHelp.swift` & `RibbonActions.swift`.
- [ ] T049 [P] [US7] **L5-07 — `Data / Drill ▸ Find anomalies`**: tạo `Sources/BIPro/Visuals/Charts/AnomalyDetector.swift`, tích hợp dải kỳ vọng + chấm ngoại lai + popover giải thích vào `Sources/BIPro/Visuals/Charts/CartesianChart.swift` & `Sources/BIPro/Panes/AnalyticsPane.swift`, mở khóa `.findAnomalies` trong `Catalog+Contextual.swift` & `RibbonActions.swift`. T042 xanh.
- [ ] T050 [US6] [US7] **Cổng Đợt 5**: Chạy `swift test --no-parallel`, kiểm ảnh Light/Dark Mode + song ngữ cho 5 visual/chế độ mới vào `build/l-out/dot5/`, cập nhật `COVERAGE.tsv`.

---

## Phase 7 (Đợt 6): Kiểm chứng Tổng Thể, Cổng Desktop 2.160, XCUITest & Đóng gói

**Mục tiêu**: Đạt trọn vẹn SC-001–SC-006 và FR-002, FR-024, FR-025.

- [ ] T051 Kiểm định hợp đồng cuối: viết test xác nhận trên toàn bộ `RibbonCatalog.allRegisteredSpecs()` có **0 mục `.pending`**, **0 mục `.unsupported`**, và trên `RibbonMenus` có **0 mục `enabled == false`** (`Tests/BIProTests/PhaseL/PhaseLRibbonZeroPendingTests.swift`).
- [ ] T052 Viết bộ XCUITest `UITests/BIProUITests/Areas/PhaseLRibbonTests.swift` bao phủ các luồng giao diện thật cho US1–US7 (chạy trên `build/BI Pro.app` sau khi xin phép người dùng vì chiếm chuột/bàn phím).
- [ ] T053 **Cổng Power BI Desktop `2.160.1151.0`**: Xuất tệp `.pbix` tổng hợp chứa toàn bộ đối tượng mới của Đợt 1–5 (23 shapes, 10 buttons, custom theme, page size/bg/wallpaper, sync slicers, groups, parameters, calculation groups, sparklines, mobile layout) → mở kiểm trên Power BI Desktop `2.160.1151.0` xác nhận **0 lỗi**; lưu bằng chứng tại `docs/phase-l-evidence/dot6/`.
- [ ] T054 Chạy toàn bộ kiểm chứng cuối:
  - `swift test --no-parallel` (toàn bộ unit test + `HoverCoverageTests` + `RibbonBilingualTests` + `RoundTripUnchangedTests`)
  - `python3 scripts/ui_coverage.py check --final` (**0 mục pending**)
  - `zsh scripts/build-app.sh release` + `codesign --verify --deep --strict "build/BI Pro.app"`
  - Cập nhật `docs/STATE.md` và `docs/PHASE_L_TASKS.md` đánh dấu hoàn thành.
