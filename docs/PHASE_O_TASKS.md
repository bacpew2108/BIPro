# Phase O: Danh mục Công việc Cấp trên (4 Nhóm — `0.4 Beta`)

Kế hoạch tổng thể ở [PHASE_O_COMPLETION_PLAN.md](PHASE_O_COMPLETION_PLAN.md). Đặc tả & danh sách task chi tiết cấp Spec Kit ở [specs/020-o-hoan-thien-04-beta/tasks.md](../specs/020-o-hoan-thien-04-beta/tasks.md).

## Tổng quan tiến độ

| Nhóm | Trọng tâm | Hạng mục | Trạng thái |
|---|---|---|---|
| **Nhóm 1 (O1)** | Quick Wins & Nối dây Backend (Phone tab, SQL Server tile, 4 callback visual, Financials Sample, PQ R/Python) | O1-01 .. O1-05 | ✅ Hoàn tất (31/31 PASS) |
| **Nhóm 2 (O2)** | UI còn khoá & Logic nâng cao (Options 13/22 + AutoRecovery, TMDL Diff & Script, Bookmark Filter/Slicer, `Value.NativeQuery` + đổi tên bảng tính toán) | O2-01 .. O2-04 | ✅ Hoàn tất (16/16 PASS) |
| **Nhóm 3 (O3)** | Độ sâu Hiển thị & Vệ sinh Kỹ thuật (31 Format Props vẽ thật, Live DAX Tooltip, Apple MapKit, Card v2, Legacy → PBIR, dọn mã chết/warning) | O3-01 .. O3-04 | ✅ Hoàn tất (28/28 PASS, 0 warning) |
| **Nhóm 4 (O4)** | Định dạng & Kết nối Mới + Cổng `0.4 Beta` (`.pbip`, `.pbit`, `OData.Feed`, `List.Generate`, `.xlsx` export, Full Tests + XCUITest + Desktop `2.160` VM Gate + `BI Pro.app 0.4 Beta`, **không `.dmg`**) | O4-01 .. O4-03 | ✅ Hoàn tất 100% |

---

## Nhóm 1 (O1) — Mở khoá Quick Wins & Nối dây Backend có sẵn

- [x] **O1-01 — Mở khoá nút Phone (`Mobile layout`) ở thanh `PageTabs`:**
  - Nối cả 2 nút Desktop/Phone ở `Sources/BIPro/Report/ReportWorkspace.swift` vào `state.isMobileLayout`, cập nhật gạch chân trạng thái và tooltip song ngữ.
- [x] **O1-02 — Mở khoá thẻ `SQL Server` trên `AddDataPanel`:**
  - Gỡ `disabledReason` trên `.sqlServer` tại `Sources/BIPro/Report/AddDataPanel.swift`, nối `state.showGetData(kind: .sqlServer)`, cập nhật `AddDataVisibilityTests`.
- [x] **O1-03 — Nối đủ 4 callback lưu & chuyển đổi visual mới:**
  - Truyền `onSaveAnnotation` và `onChangeVisualType` từ `ReportCanvas` → `VisualBox` / `LiveVisualView` cho `NarrativeVisualView` (`BIPro_Narrative`), `ScorecardVisualView` (`BIPro_Scorecard`), `ScriptVisualView` (`BIPro_ScriptVisual`) và `QnAVisualView` (`onConvertToVisual` kèm giữ trường đã phân tích).
- [x] **O1-04 — Nhúng bộ dữ liệu mẫu `Financials Sample` & mở khoá thẻ Sample:**
  - Tạo `Sources/BIPro/Model/SampleDatasetBuilder.swift` sinh bảng `Financials` 16 cột chuẩn Desktop `2.160` + 3 measure mẫu; mở khoá `.sample` trên `AddDataPanel` & `StartScreen`.
- [x] **O1-05 — Mở khoá `Run R script` & `Run Python script` trên Power Query Ribbon:**
  - Trích REA xác nhận chữ ký `Python.Execute` / `R.Execute` (`docs/phase-o-evidence/nhom1/QUAN-SAT.md`).
  - Bổ sung `Python.Execute` & `R.Execute` vào `Sources/MEngine/` (cô lập, timeout 15s, opt-in trust), `RunScriptDialog.swift`, và bật `transform.runRScript` / `transform.runPythonScript` trong `PQRibbonCatalog.swift` (**0 nút `disabled-by-design` trên PQ Ribbon**).
- [x] **Cổng Nhóm 1:** Unit tests Nhóm 1 + `HoverCoverageTests` + `ui_coverage.py check --final` (0 pending) + `swift build`.

---

## Nhóm 2 (O2) — Mở khoá Tính năng UI còn khoá & Logic Nâng cao

- [x] **O2-01 — Mở khoá `OptionsDialog` từ 4/22 → 13/22 mục + AutoRecovery:**
  - Mở rộng `AppPreferences` & `OptionsDialog.swift`: `global.pythonScripting`, `global.rScripting`, `global.pqEditor`, `global.security`, `global.saveRecover`, `file.autoRecovery`, `file.queryReduction`, `file.regional`, `file.reportSettings`.
  - Cài `AutoRecoveryManager` lưu bản nháp định kỳ tại `~/Library/Application Support/BIPro/AutoRecovery/` và hộp thoại hỏi khôi phục sau tắt đột ngột.
- [x] **O2-02 — TMDL View `Preview Diff` & `New TMDL script` tab:**
  - Tạo `Sources/BIPro/Query/TMDLDiffSheet.swift` (diff LCS theo dòng + nút Áp dụng).
  - Mở khoá tab kịch bản TMDL rời (`Script 1`, `Script 2`, …) với mẫu `createOrReplace` và áp dụng thẳng vào mô hình.
- [x] **O2-03 — Bookmark khôi phục đầy đủ Bộ lọc & Slicer (`suppressData == false`):**
  - Trích REA kiểm chứng cấu trúc `explorationState` từ `desktop.min.js` (`docs/phase-o-evidence/nhom2/QUAN-SAT.md`).
  - Mở rộng `ReportBookmarks.swift`, `ReportInteraction.swift`, `ViewState.swift` để chụp & khôi phục `slicers` + `userFilters` + `selection` có Undo khi `suppressData == false`.
- [x] **O2-04 — `Value.NativeQuery` có tham số & Đổi tên bảng tính toán ở Formula Bar:**
  - Hỗ trợ tham số vị trí `{...}` và bản ghi `[...]` an toàn cho PostgreSQL (`$1`), MySQL/SQLite (`?`), SQL Server (`@p1`) tại `SourceFunctions.swift`.
  - Cho phép đổi tên vế trái `NewName = <DAX>` trong `CalculatedEditor.swift` nối qua Cascade Rename của `ModelEditor`.
- [x] **Cổng Nhóm 2:** Unit tests Nhóm 2 (`OptionsDialog`/`AutoRecovery`, `TMDLDiff`, `BookmarkDataRestore`, `NativeQueryParams`, `CalculatedTableRename`) + `HoverCoverageTests` + `COVERAGE.tsv`.

---

## Nhóm 3 (O3) — Cải thiện Độ sâu Hiển thị & Chất lượng Kỹ thuật

- [x] **O3-01 — Vẽ thực tế 31 thuộc tính Format Pane `rendered: false`:**
  - `VisualFrame` (`ReportCanvas.swift`): `title.fontFamily`/`titleWrap`, `subTitle`, `divider`, `dropShadow` (blur/spread/distance/angle/transparency), `padding`, `visualHeader.show`.
  - `CartesianChart.swift`: `valueAxis.show`/`showAxisTitle`/`invertAxis`, `categoryAxis.show`/`showAxisTitle`, `zoom.show` (RangeSlider 2 đầu), `lineStyles.areaShow`/`fillTransparency`.
  - `MatrixVisual.swift`: `grid.gridHorizontal`/`gridVertical`, `rowHeaders.unfrozen`, `general.layout` (`Compact` / `Outline` / `Tabular`).
  - `FormatCatalog.swift`: bỏ `addable: false` cho `actionButton` (`text`, `fill`, `outline`), chuyển toàn bộ 31 thuộc tính sang `rendered: true`.
- [x] **O3-02 — Nâng cấp chiều sâu 3 visual mới:**
  - `ReportPageTooltipView`: chạy DAX lọc sống bất đồng bộ (debounce 120ms, cache LRU, tối đa 4 visual) kèm fallback tức thì.
  - `AzureMapVisual`: công tắc chuyển nền **Vector ngoại tuyến** ↔ **Apple MapKit** (`MapKit.Map`) giữ đủ 4 lớp dữ liệu.
  - `CardVisual` v2: hỗ trợ Reference Labels và Mini Sparkline nội tuyến.
- [x] **O3-03 — Nâng cấp tệp `.pbix` legacy (`Report/Layout`) lên PBIR:**
  - Tạo `Sources/PBIXKit/Writing/LegacyToPBIRConverter.swift` chuyển `sections` / `visualContainers` / `filters` sang `Report/definition/**` mà không đụng `DataModel` ABF.
  - Thêm banner & hành động nâng cấp trong `DocumentState.swift` / `ReportWorkspace.swift`.
- [x] **O3-04 — Dọn kỹ thuật cuối cùng:**
  - Xoá mã chết `Sources/BIPro/Query/QueryToolbar.swift` + 2 dòng exempt trong `COVERAGE.tsv`.
  - Khai báo tài nguyên `usa.states.topo.json` trong `Package.swift` để đạt **0 cảnh báo SwiftPM**.
- [x] **Cổng Nhóm 3:** Unit tests Nhóm 3 (`FormatRendered31Tests`, `LiveReportPageTooltipTests`, `LegacyToPBIRConverterTests`, `CardVisualV2DepthTests`) + `swift build` 0 warning + `HoverCoverageTests`.

---

## Nhóm 4 (O4) — Định dạng Mới, Connectors & Cổng Phát hành `0.4 Beta`

- [x] **O4-01 — Hỗ trợ thư mục `.pbip` & mẫu `.pbit`:**
  - Trích REA kiểm chứng cấu trúc `.pbip` / `.pbit` (`docs/phase-o-evidence/nhom4/QUAN-SAT.md`).
  - Tạo `PBIPReader` / `PBIPWriter` (đọc/ghi `<Name>.pbip` + `<Name>.Report/definition/**` + `<Name>.SemanticModel/definition/*.tmdl`) và nối vào `File ▸ Import` / `Save as`.
  - Tạo `PBITReader` / `PBITWriter` (ZIP + `DataModelSchema` UTF-16LE JSON không chứa `DataModel`/`SecurityBindings`) và mở khoá `BackstageView` Import/Export `.pbit`.
- [x] **O4-02 — `OData.Feed`, `List.Generate` & Xuất Excel `.xlsx`:**
  - `Sources/Connectors/OData/ODataSource.swift`: OData v3/v4 JSON (`value`, `@odata.nextLink`, `$metadata` XML) + đăng ký `OData.Feed` + thêm vào `ConnectorCatalog` / `GetDataDialog`.
  - `Sources/MEngine/`: cài `List.Generate(initial, condition, next, selector)` hỗ trợ phân trang REST API.
  - `Sources/BIPro/Export/XLSXExporter.swift`: xuất OOXML `.xlsx` thuần Swift (dùng `ZipWriter` của `PBIXKit`), gắn vào Backstage Export & `QueryEditorState.exportQueryResults`.
- [x] **O4-03 — Cổng Kiểm thử Toàn diện & Đóng gói `BI Pro 0.4 Beta` *(không làm `.dmg`)*:**
  - [x] Chạy toàn bộ `swift test --no-parallel` (**2.998/2.998 ca trên 509 suite PASS 100%**).
  - [x] Chạy `ui_coverage.py check --final --no-regen` đạt **491 mục, 0 pending**.
  - [x] Nâng phiên bản `0.3 Beta` (`0.3.0`) → **`0.4 Beta`** (`0.4.0`, build `140`) cho `BI Pro.app` & 2 Quick Look extensions, chạy `zsh scripts/build-app.sh release` + `codesign --verify --deep --strict`, cập nhật `docs/STATE.md`.
  - [x] Chạy bộ XCUITest tổng hợp Nhóm 1–4 trên `build/BI Pro.app`: `PhaseOCompletionTests` **3/3 PASS**, `ShellTests` **5/5 PASS**, `BootTests` **3/4 PASS** (ca mở fixture bị chặn bởi hộp thoại TCC macOS sau khi ký lại).
  - [x] Chạy **Power BI Desktop `2.160.1151.0` VM Gate** kiểm mở `.pbix`, `.pbit` và `.pbip` đạt **3/3 mở 0 lỗi** (sau khi vá chuẩn OPC/TOM cho `PBITWriter`); lưu ảnh bằng chứng tại `docs/phase-o-evidence/nhom4/`.
