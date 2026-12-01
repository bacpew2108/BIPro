# Tasks: Phase O — Hoàn thiện Toàn diện Ứng dụng (`0.4 Beta`)

**Đầu vào**: `specs/020-o-hoan-thien-04-beta/` (`spec.md`, `plan.md`, `research.md` R1–R14, `data-model.md`, `contracts/phase-o-contracts.md`), kế hoạch cấp trên `docs/PHASE_O_COMPLETION_PLAN.md` và `docs/PHASE_O_TASKS.md`.

**Quy ước**: `- [ ] T### [P?] [US?] Mô tả kèm đường dẫn`. `[P]` = độc lập file. Thực hiện theo TDD (test đỏ trước → cài đặt → test xanh); bước W0 của nhóm có `[SUY ĐOÁN]` trích bằng chứng REA vào `docs/phase-o-evidence/nhom<N>/QUAN-SAT.md` trước khi viết code.

**Phạm vi phiên bản**: Đích **`0.4 Beta`** (`0.4.0`), **bỏ đóng gói `.dmg`**.

---

## Phase 0: Setup & Hợp đồng AXID

- [x] T001 Tạo thư mục `Tests/BIProTests/PhaseO/`, `Tests/MEngineTests/PhaseO/`, `Tests/PBIXKitTests/PhaseO/`, `docs/phase-o-evidence/nhom1..nhom4/`.
- [x] T002 [P] Khai báo trước các mã trợ năng `bipro.*` theo `contracts/phase-o-contracts.md` §1 vào `Sources/BIPro/DesignSystem/AccessibilityID.swift`, `UITests/BIProUITests/Support/IDs.swift` và `specs/017-i-ui-test-xcode/contracts/accessibility-identifiers.md` (giữ xanh `AXIDContractTests`).

---

## Nhóm 1 (O1): US1 & US2 — Mở khoá Quick Wins & Nối dây Backend (P1) 🎯

### W0 — Quan sát REA Nhóm 1
- [x] T003 [US2] Dùng bộ DLL/JS cục bộ (`build/k-out/dot2-rea/dlls/`, `build/l-out/rea/`) xác minh chữ ký hàm M chuẩn Power BI Desktop `2.160.1151.0` cho `Python.Execute` và `R.Execute` (`dataset` input, bảng `[Name, Value]`), ghi vào `docs/phase-o-evidence/nhom1/QUAN-SAT.md`.

### Test đỏ trước (TDD)
- [x] T004 [P] [US1] Viết test `Tests/BIProTests/PhaseO/PhaseODot1QuickWinsTests.swift`.
- [x] T005 [P] [US2] Viết test `Tests/MEngineTests/PhaseO/ScriptMFunctionTests.swift`.

### Cài đặt Nhóm 1
- [x] T006 [P] [US1] **O1-01**: Mở khoá nút Phone trên `PageTabs` tại `Sources/BIPro/Report/ReportWorkspace.swift`.
- [x] T007 [P] [US1] **O1-02**: Mở khoá thẻ `SQL Server` tại `Sources/BIPro/Report/AddDataPanel.swift` nối `state.showGetData(kind: .sqlServer)`, cập nhật `AddDataPanelTests`.
- [x] T008 [US1] **O1-03**: Truyền `onSaveAnnotation` và `onConvertQnA` từ `Sources/BIPro/Report/ReportCanvas.swift` → `VisualContainerView` / `Sources/BIPro/Report/LiveVisual.swift` cho đủ 4 visual (`NarrativeVisualView`, `ScorecardVisualView`, `ScriptVisualView`, `QnAVisualView`).
- [x] T009 [P] [US1] **O1-04**: Tạo `Sources/BIPro/Model/SampleDatasetBuilder.swift` (16 cột `Financials` + 3 measure mẫu) và mở khoá thẻ Sample trên `AddDataPanel.swift` & `Sources/BIPro/Shell/StartScreen.swift`.
- [x] T010 [US2] **O1-05**: Tạo `Sources/MEngine/Library/ScriptFunctions.swift` (`Python.Execute`, `R.Execute`, cô lập, timeout 15s, opt-in trust), tạo `Sources/BIPro/Query/Editor/Dialogs/RunScriptDialog.swift`, mở khoá `transform.runRScript` & `transform.runPythonScript` trong `Sources/BIPro/Query/Editor/PQRibbonCatalog.swift` và cập nhật `PQRibbonCatalogTests` / `COVERAGE.tsv`.
- [x] T011 [US1][US2] **Cổng Nhóm 1**: 31/31 unit tests PASS + `HoverCoverageTests` + `CoverageLedgerTests` + `AXIDContractTests` + `ui_coverage.py check --final --no-regen` (0 pending).

---

## Nhóm 2 (O2): US3, US4 & US5 — Mở khoá UI còn khoá & Logic Nâng cao

### W0 — Quan sát REA Nhóm 2
- [x] T012 [US5] Trích cấu trúc `explorationState` và danh mục 22 `kooptionsdialog*.pht`, ghi vào `docs/phase-o-evidence/nhom2/QUAN-SAT.md`.

### Test đỏ trước (TDD)
- [x] T013 [P] [US3] Viết test Nhóm 2 (Options, AutoRecovery) trong `Tests/BIProTests/PhaseO/PhaseODot2Tests.swift`.
- [x] T014 [P] [US4] Viết test TMDL Diff & Script trong `Tests/BIProTests/PhaseO/PhaseODot2Tests.swift`.
- [x] T015 [P] [US5] Viết test `Tests/PBIXKitTests/PhaseO/BookmarkExplorationTests.swift` và NativeQuery/CalcRename trong `Tests/BIProTests/PhaseO/PhaseODot2Tests.swift`.

### Cài đặt Nhóm 2
- [x] T016 [US3] **O2-01 (Options & Preferences)**: Mở rộng `Sources/BIPro/Settings/AppPreferences.swift` và mở khoá 9 mục cục bộ (13/22) trong `Sources/BIPro/Shell/OptionsDialog.swift`.
- [x] T017 [US3] **O2-01 (AutoRecovery)**: Tạo `Sources/BIPro/Shell/AutoRecoveryManager.swift`.
- [x] T018 [P] [US4] **O2-02**: Tạo `Sources/BIPro/Query/TMDLDiffSheet.swift`, mở khoá nút `Preview Diff` ở `Sources/BIPro/Query/CodeActionBar.swift` và nút `New TMDL script` nhiều tab rời ở `Sources/BIPro/Query/QueryWorkspaces.swift`.
- [x] T019 [US5] **O2-03**: Mở rộng `Sources/PBIXKit/Writing/PBIRBookmarkPatch.swift`, `Sources/BIPro/Report/Edit/BookmarkExport.swift` và `Sources/BIPro/Report/ReportInteraction.swift` (Undo stack khôi phục bookmark).
- [x] T020 [P] [US5] **O2-04**: Cài `NativeQueryParameterizer` trong `Sources/BIPro/Query/SourceFunctions.swift` và đổi tên bảng tính toán qua `CascadeRenamePlanner` trong `Sources/BIPro/Model/Edit/CalculatedEditor.swift`.
- [x] T021 [US3][US4][US5] **Cổng Nhóm 2**: 16/16 unit tests Nhóm 2 PASS + `HoverCoverageTests` + `ui_coverage.py check --final --no-regen`.

---

## Nhóm 3 (O3): US6 & US7 — Độ sâu Hiển thị & Vệ sinh Kỹ thuật

### Test đỏ trước (TDD)
- [x] T022 [P] [US6] Viết test 31 Format Props & `actionButton` trong `Tests/BIProTests/PhaseO/PhaseODot3Tests.swift`.
- [x] T023 [P] [US6] Viết test Live Tooltip, Azure Map MapKit, Card v2 trong `Tests/BIProTests/PhaseO/PhaseODot3Tests.swift`.
- [x] T024 [P] [US7] Viết test `Tests/PBIXKitTests/PhaseO/LegacyToPBIRConverterTests.swift`.

### Cài đặt Nhóm 3
- [x] T025 [US6] **O3-01 (VisualFrame)**: Vẽ `title.fontFamily`/`titleWrap`, `subTitle`, `divider`, `dropShadow`, `padding` trong `Sources/BIPro/Report/ReportCanvas.swift`.
- [x] T026 [P] [US6] **O3-01 (CartesianChart)**: Vẽ `valueAxis`, `categoryAxis`, `zoom` RangeSlider 2 đầu, `lineStyles.areaShow` & `fillTransparency` trong `Sources/BIPro/Visuals/Charts/CartesianChart.swift`.
- [x] T027 [P] [US6] **O3-01 (MatrixVisual)**: Vẽ `gridHorizontal`/`gridVertical` và `Compact`/`Outline`/`Tabular` trong `Sources/BIPro/Visuals/Matrix/MatrixVisual.swift`.
- [x] T028 [US6] **O3-01 (FormatCatalog)**: Bỏ `addable: false` cho `actionButton` và cập nhật `rendered: true` cho toàn bộ 31 thuộc tính trong `Sources/BIPro/Report/Edit/FormatCatalog.swift`.
- [x] T029 [P] [US6] **O3-02 (Live Tooltip)**: Nâng cấp `Sources/BIPro/Visuals/Tooltip/ReportPageTooltip.swift` với `LiveTooltipLoader` (120ms debounce, LRU 32 mục).
- [x] T030 [P] [US6] **O3-02 (Azure Map + Card v2)**: Thêm chế độ `Apple MapKit` vào `Sources/BIPro/Visuals/Map/AzureMapVisual.swift` và Reference Labels + Mini Sparkline vào `Sources/BIPro/Visuals/Cards/CardVisual.swift`.
- [x] T031 [P] [US7] **O3-03 (Legacy → PBIR)**: Tạo `Sources/PBIXKit/Writing/LegacyToPBIRConverter.swift` và gắn banner nâng cấp trong `DocumentState+Report.swift` & `ReportWorkspace.swift`.
- [x] T032 [P] [US7] **O3-04 (Dọn kỹ thuật)**: Xoá `Sources/BIPro/Query/QueryToolbar.swift`, gỡ 2 dòng exempt trong `COVERAGE.tsv`, loại trừ `usa.states.topo.json` trong `Package.swift` (0 warning SwiftPM).
- [x] T033 [US6][US7] **Cổng Nhóm 3**: 28/28 unit tests Nhóm 3 PASS + 0 cảnh báo SwiftPM + `HoverCoverageTests` + `ui_coverage.py check --final --no-regen`.

---

## Nhóm 4 (O4): US8 — Định dạng Mới, Connectors & Cổng `0.4 Beta` *(không `.dmg`)*

### W0 — Quan sát REA Nhóm 4
- [x] T034 [US8] Trích cấu trúc manifest `.pbip` / `.pbir` / `.pbism` và `DataModelSchema` `.pbit`, ghi vào `docs/phase-o-evidence/nhom4/QUAN-SAT.md`.

### Test đỏ trước (TDD)
- [x] T035 [P] [US8] Viết test `Tests/PBIXKitTests/PhaseO/PBIPAndPBITTests.swift`.
- [x] T036 [P] [US8] Viết test `Tests/ConnectorsTests/ODataSourceTests.swift` và `Tests/MEngineTests/PhaseO/ListGenerateTests.swift`.
- [x] T037 [P] [US8] Viết test `Tests/BIProTests/PhaseO/XLSXExporterTests.swift`.

### Cài đặt Nhóm 4
- [x] T038 [US8] **O4-01 (`.pbip`)**: Tạo `Sources/PBIXKit/PBIP/PBIPPackage.swift`, nối `File ▸ Import` và `Save as .pbip` trong `DocumentState+Export.swift` & `BackstageView.swift`.
- [x] T039 [US8] **O4-01 (`.pbit`)**: Tạo `Sources/PBIXKit/PBIT/PBITPackage.swift`, mở khoá `Import / Export Power BI Template (.pbit)` trên `BackstageView.swift`.
- [x] T040 [P] [US8] **O4-02 (`OData.Feed`)**: Tạo `Sources/Connectors/OData/ODataSource.swift`, đăng ký `OData.Feed` trong `SourceFunctions.swift`, thêm vào `ConnectorCatalog.swift`, `GetDataDialog.swift` và cập nhật `DataSourceContractTests` / `COVERAGE.tsv`.
- [x] T041 [P] [US8] **O4-02 (`List.Generate`)**: Bổ sung `List.Generate` trong `Sources/MEngine/Library/ValueList.swift`.
- [x] T042 [P] [US8] **O4-02 (`.xlsx` Export)**: Tạo `Sources/BIPro/Export/XLSXExporter.swift`, gắn vào `BackstageView.swift`, `DocumentState+Export.swift` và `QueryEditorState+Dot4.swift`.

### Cổng Kiểm thử Toàn diện & Đóng gói `BI Pro 0.4 Beta` *(bỏ `.dmg`)*
- [x] T043 [US8] Viết bộ XCUITest tổng hợp `UITests/BIProUITests/Areas/PhaseOCompletionTests.swift` và đăng ký nhóm `phaseo` trong `UITests/groups.txt`.
- [x] T044 [US8] Nâng phiên bản `0.3.0` (`0.3 Beta`) → **`0.4.0` (`0.4 Beta`, build `140`)** tại `scripts/build-app.sh` và `Sources/BIPro/App.swift` *(không tạo `.dmg`)*.
- [x] T045 [US8] Chạy toàn bộ `swift test --no-parallel`: **2.998/2.998 ca trên 509 suite PASS 100%** (0 warning SwiftPM).
- [x] T046 [US8] Chạy `python3 scripts/ui_coverage.py check --final --no-regen` (**491 mục, 0 pending**) và đóng gói `zsh scripts/build-app.sh release` + `codesign --verify --deep --strict "build/BI Pro.app"` PASS.
- [x] T047 [US8] Chạy XCUITest `zsh scripts/ui-test.sh --group phaseo` (**3/3 PASS**) + `ShellTests` (**5/5 PASS**) + `BootTests` (**3/4 PASS**) trên `build/BI Pro.app`.
- [x] T048 [US8] Chạy **Power BI Desktop `2.160.1151.0` VM Gate** kiểm `.pbix`, `.pbit` (đã vá chuẩn OPC/TOM) và `.pbip` đạt **3/3 mở 0 lỗi**; lưu ảnh chụp đã cắt tại `docs/phase-o-evidence/nhom4/desktop-2160-pbix-gate.png` và `desktop-2160-pbit-gate.png`.
- [x] T049 [US8] Cập nhật hoàn tất `docs/PHASE_O_TASKS.md`, `specs/020-o-hoan-thien-04-beta/tasks.md`, `docs/STATE.md` (`0.4 Beta`).
