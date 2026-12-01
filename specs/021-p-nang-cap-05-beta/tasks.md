# Tasks: Phase P — BI Pro `0.5 Beta` (4 Hướng Nâng cấp)

## P0: Chốt `0.4 Beta` & Hợp đồng AXID
- [x] T001 Push commit `6a69d31` (`0.4 Beta`) lên `origin/main`.
- [x] T002 Tạo `docs/PHASE_P_PLAN.md`, `docs/PHASE_P_TASKS.md`, `specs/021-p-nang-cap-05-beta/`.
- [x] T003 Đồng bộ 10 AXID Phase P trên `AccessibilityID.swift`, `IDs.swift` và `accessibility-identifiers.md`.

## Hướng A (P1): SQL Query Folding, Incremental Refresh & Web/OAuth2
- [x] T004 Tạo `Sources/Connectors/Folding/SQLFoldingEngine.swift` (4 dialect SQL + 8 phép biến đổi M).
- [x] T005 Nối chỉ báo folding + sheet *View Native Query* vào `AppliedStepsView.swift`, `ViewNativeQuerySheet.swift` và `SourceFunctions.swift`.
- [x] T006 Cài `IncrementalRefreshPolicy` (`RangeStart`/`RangeEnd`) vào `Sources/PBIXKit/Model/IncrementalRefreshPolicy.swift` và `IncrementalRefreshSheet.swift`.
- [x] T007 Tạo `Sources/Connectors/Web/HTMLTableParser.swift` (`Web.Page`) và `Sources/Connectors/Web/OAuth2PKCEClient.swift` (PKCE + Keychain + auto-refresh).
- [x] T008 Viết & chạy xanh unit tests P1 (`SQLFoldingEngineTests`, `IncrementalRefreshTests`, `WebPageAndOAuth2Tests` — 11/11 PASS).

## Hướng B (P2): Performance Analyzer 3 Pha, DirectQuery & DAX Formatter
- [x] T009 Nâng cấp `PerformanceAnalyzerPane.swift` & `ReportInteraction.swift` (3 pha DAX/Visual/Other, *Copy query*, *Run in DAX query view*, sort, Clear, Export JSON).
- [x] T010 Cài `TableStorageMode` + `DirectQueryRouter.swift` (tái dùng `SQLFoldingEngine`) + mở khoá mục #14/22 `DirectQuery` trong `OptionsDialog.swift`.
- [x] T011 Gắn nút *Format DAX* (`⇧⌥F`, `AXID.daxFormat`) vào `CodeActionBar.swift`.
- [x] T012 Viết & chạy xanh unit tests P2 (`PerformanceAnalyzerTests`, `DirectQueryRouterTests`, `DAXFormatterPhasePTests` — 9/9 PASS).

## Hướng C (P3): Custom Visuals `.pbiviz`, Xuất `.pptx` & `.pbip` Native Sync
- [x] T013 Tạo `Sources/PBIXKit/PBIR/PBIVizPackage.swift`, `Sources/BIPro/Visuals/Custom/PBIVizBridge.swift` (CSP + opt-in trust + selection bridge).
- [x] T014 Tạo `Sources/BIPro/Export/PPTXExporter.swift` (OOXML 16:9 thuần Swift) + nối `DocumentState+Export.swift`, `ExportSheet.swift`, `BackstageView.swift`, `ShellView.swift`.
- [x] T015 Nâng cấp `.pbip` Native Document (`pbipProjectURL` + `saveToPBIPProject`) + `Sources/BIPro/Shell/PBIPFileWatcher.swift` + banner tải lại trên `ReportWorkspace.swift`.
- [x] T016 Viết & chạy xanh unit tests P3 (`PBIVizRuntimeTests`, `PPTXExporterTests`, `PBIPNativeWorkflowTests` — 5/5 PASS).

## Hướng D (P4): PBIT Parameter Prompt, Quy mô 1M–10M dòng & Cổng `0.5 Beta`
- [x] T017 Tạo `Sources/BIPro/Shell/PBITParameterSheet.swift` (`PBITParameterInjector`) và nối luồng nhập tham số vào `DocumentState+Export.swift` & `ShellView.swift`.
- [x] T018 Tối ưu đa nhân `Sources/ColumnStore/ParallelAggregation.swift` + `Tests/DAXEngineTests/PhaseP/DAXScalePerformanceTests.swift` (`BIPRO_HEAVY=1`: 1M dòng đạt **122 ms**).
- [x] T019 Xử lý 3 cảnh báo deprecated `accessibilityAttributeValue` ở `TableWorkspace.swift` (0 warning, `GridAccessibilityTests` 2/2 PASS).
- [x] T020 Viết `UITests/BIProUITests/Areas/PhasePCompletionTests.swift` (nhóm `phasep`), nâng phiên bản **`0.5 Beta`** (`0.5.0`, build `150`, không `.dmg`), full `swift test --no-parallel` **3.018/3.018 PASS** + `COVERAGE.tsv` **492/0 pending** + `build-app.sh release` + `codesign --verify` + cập nhật `docs/STATE.md`.
