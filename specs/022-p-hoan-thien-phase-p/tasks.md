---
description: "Danh sách việc — Hoàn thiện Phase P → 0.5.1 Beta"
---

# Tasks: Hoàn thiện Phase P → 0.5.1 Beta

**Đầu vào**: `specs/022-p-hoan-thien-phase-p/` — [spec.md](spec.md), [plan.md](plan.md), [research.md](research.md), [data-model.md](data-model.md), [contracts/phase-p2-contracts.md](contracts/phase-p2-contracts.md), [quickstart.md](quickstart.md). Quan sát: `docs/phase-p-evidence/QUAN-SAT.md`.

**Test**: có, viết trước (CLAUDE.md: `/tdd` khi viết code). Mỗi việc test phải đỏ trước khi làm việc cài đặt tương ứng.

**Golden** (chỉ đọc, không ghi đè): `docs/phase-p-evidence/vm/cv_file.pbix`, `docs/phase-p-evidence/vm/pbip-desktop/`, `docs/phase-p-evidence/vm/dot4-desktop.pbit`, `docs/phase-p-evidence/pbiviz/biproProbe.pbiviz`. Test chép golden vào thư mục tạm trước khi sửa.

## Định dạng: `[ID] [P?] [Story] Mô tả`

- **[P]**: làm song song được (khác tệp, không chờ việc chưa xong).
- **[Story]**: US1 custom visual, US2 `.pbip`, US3 `.pbit`, US4 cổng.

---

## Phase 1: Chuẩn bị

- [X] T001 Thêm thư mục `Sources/BIPro/Model/Build/` và `Tests/BIProTests/PhaseP2/`; thêm hàm tiện ích test `PhaseP2Fixtures` (đường dẫn golden ở `docs/phase-p-evidence/`, chép sang `FileManager.temporaryDirectory`, `#require` khi thiếu tệp) trong `Tests/BIProTests/PhaseP2/PhaseP2Fixtures.swift`
- [X] T002 [P] Lấy golden SC-005 trên VM (được phép lái VM đợt này): mở `dot4-desktop.pbit` trong Desktop 2.160 với `pMinAmount = 200`, `pRegion = North`, Load, chạy `EVALUATE '<bảng>'` cho từng bảng trong DAX Query View, lưu `docs/phase-p-evidence/vm/dot4-golden/<bảng>.tsv` (UTF-8, tab, dòng đầu là tên cột); ảnh cắt che tên tài khoản; dọn thư mục VM; ghi bước vào `docs/phase-p-evidence/QUAN-SAT.md` §3.4
- [X] T003 [P] Thêm hằng AXID theo contracts §5 (`moreVisuals`, `moreVisuals.fromFile`, `cv.caution{,.import,.cancel,.dontShow}`, `cv.importSuccess`, `vis.custom.<guid>`, `cv.host{,.trust,.error}`, `pbip.reloadBanner.{apply,dismiss}`, `pbit.parameterPrompt.{load,cancel,param.<tên>}`) trong `Sources/BIPro/DesignSystem/AccessibilityID.swift`, và dòng tương ứng (trạng thái pending) trong `docs/ui-test/COVERAGE.tsv`

---

## Phase 2: Nền tảng (chặn US2 và US3)

**Mục đích**: `ModelDefinition` + `ModelBuilder` — biến định nghĩa mô hình (TOM JSON của `.pbit`, TMDL của `.pbip`) thành mô hình qua `ModelEdit` T3 (research R3).

- [X] T004 [P] Test `ModelDefinition(tomJSON:)` đọc `DataModelSchema` (UTF-16LE không BOM) của `dot4-desktop.pbit`: đủ bảng, cột (`dataType`, `sourceColumn`, `formatString`, `isHidden`), measure, phân vùng `.m`, quan hệ, biểu thức tham số (`isParameter` khi có `IsParameterQuery=true`), annotation `__PBI_TimeIntelligenceEnabled`; bảng `LocalDateTable_*`/`DateTableTemplate_*` có `isAutoDateTable = true` — trong `Tests/BIProTests/PhaseP2/ModelDefinitionTests.swift`
- [X] T005 [P] Test `ModelDefinition(tmdl:)` từ `pbip-desktop/cvproj.SemanticModel/definition/` (qua `TMDLParser.parse`): số bảng/cột/measure/quan hệ bằng số khối trong TMDL gốc; khối `expression` thành `ExprDef` — trong `Tests/BIProTests/PhaseP2/ModelDefinitionTests.swift`
- [X] T006 Cài đặt `ModelDefinition` (`TableDef`, `ColumnDef`, `MeasureDef`, `RelDef`, `ExprDef`, `partition: .m | .dax | .none`) với hai init trong `Sources/BIPro/Model/Build/ModelDefinition.swift`
- [X] T007 Test `ModelBuilder.build`: định nghĩa có bảng Enter Data + bảng tham chiếu bảng đó + tham số → các bảng nạp theo thứ tự phụ thuộc, tham số đã tiêm có tác dụng, measure/quan hệ/cột tính toán có mặt, `tableErrors` rỗng; một bảng nguồn hỏng → chỉ bảng đó vào `tableErrors`, quan hệ tới nó bị bỏ kèm cảnh báo, các bảng khác vẫn nạp; annotation thời gian tự động → `AutoDateTime` tạo lại bảng ngày — trong `Tests/BIProTests/PhaseP2/ModelBuilderTests.swift`
- [X] T008 Cài đặt `ModelBuilder.build(_:reportParts:progress:)`: bắt đầu từ `NewDocument.blank()`, sắp thứ tự phụ thuộc phân vùng M (tham chiếu tên bảng/biểu thức), đánh giá bằng `MEvaluator` + `SourceFunctions.bindings` (như `RefreshCoordinator.evaluateAll`), phát `addTable` qua `TableLoader.edits`, `updateColumn`, `addMeasure`, `addCalculatedColumn`, `addCalculatedTable`, `addRelationship`, `setQuery` trong một lần `modelEditor.apply`, gắn `reportParts` vào archive — trong `Sources/BIPro/Model/Build/ModelBuilder.swift`
- [X] T009 Ghép thử: dựng từ `dot4-desktop.pbit` với giá trị mặc định, ghi `.pbix` bằng `PBIXWriter` T3, đọc lại bằng `Workspace(data:)` không lỗi — trong `Tests/BIProTests/PhaseP2/ModelBuilderTests.swift`

**Điểm kiểm**: `swift test --filter "ModelDefinition|ModelBuilder"` qua.

---

## Phase 3: US1 — Custom visual `.pbiviz` (P1) 🎯 MVP

**Mục tiêu**: nhập, vẽ bằng JS thật của gói, lưu như Desktop, mở tệp Desktop có custom visual.

**Kiểm độc lập**: nhập `biproProbe.pbiviz` vào báo cáo Nhom6, gán trường, visual hiện "Update count: N" (N ≥ 1); lưu `.pbix`, mở lại vẫn còn; `cv_file.pbix` vẽ được sau khi tin cậy.

### Test (viết trước)

- [X] T010 [P] [US1] Test `PBIVizReader.read` trên `biproProbe.pbiviz`: guid, `displayName`, `apiVersion`, `capabilities.dataRoles` (`category` Grouping, `measure` Measure), mapping `categorical` với `categoryRoles = ["category"]`, `valueRoles = ["measure"]`, `rawPbivizJSON` trùng byte tệp trong ZIP; lỗi `notZip`, `missingDescriptor`, `invalidGUID` (guid rỗng hoặc có ký tự ngoài chữ/số), `emptyScript` — trong `Tests/PBIXKitTests/PBIVizPackageTests.swift`
- [X] T011 [P] [US1] Test `PBIVizEmbedding`: `parts(for:)` cho đúng 2 đường dẫn `Report/CustomVisuals/<guid>/package.json` và `…/resources/<guid>.pbiviz.json` (byte = `rawPbivizJSON`); `addingResourcePackage` trên `report.json` không có/có sẵn `resourcePackages` cho cấu trúc trùng `cv_file.pbix` (`type: "CustomVisual"`, item `type: "CustomVisualMetadata"`, `path: "<guid>.pbiviz.json"`) và giữ byte phần còn lại; gọi hai lần không nhân đôi; `packages(in:)` đọc lại gói từ phần của `cv_file.pbix`; `publicCustomVisuals` — trong `Tests/PBIXKitTests/PBIVizEmbeddingTests.swift`
- [X] T012 [P] [US1] Test `CustomVisualQueryAdapter.standardVisual`: visual `visualType = guid` với `queryState.category` + `queryState.measure` → visual chuẩn có `Category`/`Y`, `VisualQuerySpecReader` sinh DAX giống biểu đồ cột cùng trường; mapping `single` → card; `table` → bảng; `matrix` → `nil` — trong `Tests/BIProTests/PhaseP2/CustomVisualQueryAdapterTests.swift`
- [X] T013 [P] [US1] Test `PBIVizDataViewEncoder.encode`: `DataView.categorical` → JSON có `metadata.columns[].roles.category == true`/`roles.measure == true`, `queryName`, `displayName`, `isMeasure`, `categorical.categories[0].values` và `values[0].values` đúng thứ tự; `.single` → `single.value`; `.table` → `table.columns/rows` — trong `Tests/BIProTests/PhaseP2/PBIVizDataViewEncoderTests.swift`
- [X] T014 [P] [US1] Test host JS (WKWebView thật, `@MainActor`): nạp `biproProbe.pbiviz` với DataView mẫu → nhận message `biproRendered`, `document.body.innerText` chứa "Update count: 1"; gọi update lần nữa → "Update count: 2"; JS gọi `fetch("https://example.com/x")` và `fetch("file:///etc/hosts")`, `new Image().src = "https://…"` → cả ba bị từ chối (promise reject / sự kiện `error`), trang báo về message `biproProbeBlocked` với đủ 3 mục; `window.onerror` → message `biproError`; đo thời gian từ khi có DataView tới `biproRendered` < 2 s (mục tiêu hiệu năng plan) — trong `Tests/BIProTests/PhaseP2/CustomVisualHostTests.swift`
- [X] T015 [P] [US1] Test lưu/mở: mở Nhom6 (chép tạm), `importCustomVisual(from: biproProbe.pbiviz)`, `insertCustomVisual(guid:)`, gán trường, lưu `.pbix` → archive có 2 phần gói (byte gói trùng, SC-004), `report.json` có gói `CustomVisual`, visual có `visualType = guid`, `queryState` khoá theo tên vai trò; mở lại → `Workspace.customVisuals[guid]` có gói; mở `cv_file.pbix` → nhận gói; visual chỉ có trong `publicCustomVisuals` → giữ nguyên khi lưu (FR-009) — trong `Tests/BIProTests/PhaseP2/CustomVisualPersistenceTests.swift`

### Cài đặt

- [X] T016 [P] [US1] Mở rộng `PBIVizPackage` (`capabilities`, `rawPbivizJSON`, `packageJSON`) và `PBIVizReader`, kiểm hợp lệ "là ZIP; có đúng một `*.pbiviz.json`; `visual.guid` không rỗng, chỉ gồm chữ/số; `content.js` không rỗng"; đọc `conditions` (giới hạn `max` theo vai trò) vào `PBIVizMapping`; `packageJSON` ghi lại dạng gọn với khoá như `cv_file.pbix` — trong `Sources/PBIXKit/PBIR/PBIVizPackage.swift`
- [X] T017 [P] [US1] Tạo `PBIVizEmbedding` (nối byte kiểu `PBIRResourcePatch`) trong `Sources/PBIXKit/PBIR/PBIVizEmbedding.swift`
- [X] T018 [US1] Thêm `customVisuals: [String: PBIVizPackage]` và `publicCustomVisualGUIDs` vào `Workspace`, nạp bằng `PBIVizEmbedding.packages(in:)` khi mở, trong `Sources/BIPro/Workspace.swift`
- [X] T019 [US1] Gói nhập trong phiên đi vào `addedParts` + vá `report.json` khi lưu trong `Sources/BIPro/Report/Edit/LayoutEditor+Resources.swift`
- [X] T020 [P] [US1] Tạo `CustomVisualQueryAdapter` trong `Sources/BIPro/Visuals/Custom/CustomVisualQueryAdapter.swift`
- [X] T021 [P] [US1] Tạo `PBIVizDataViewEncoder` trong `Sources/BIPro/Visuals/Custom/PBIVizDataViewEncoder.swift`
- [X] T022 [US1] Viết lại HTML host trong `Sources/BIPro/Visuals/Custom/PBIVizBridge.swift`: dựng `window.powerbi.visuals.plugins` trước JS gói; `plugins[guid].create({element, host})` rồi `update({dataViews, viewport, type, operationKind: 0})`; host stub theo research R5 (`createSelectionManager`, `createSelectionIdBuilder`, `colorPalette.getColor` theo theme, `tooltipService`, `eventService`, `locale`, `persistProperties` no-op `[SUY ĐOÁN]`, `fetchMoreData → false`, `displayWarningIcon`, `hostCapabilities.allowInteractions`); CSP `default-src 'none'; script-src 'unsafe-inline' 'unsafe-eval'; style-src 'unsafe-inline'; img-src data: blob:; font-src data:`; bỏ `window.renderBIProVisual`
- [X] T023 [US1] Tạo `CustomVisualHostView` (`NSViewRepresentable` WKWebView, `WKWebsiteDataStore.nonPersistent()`, `WKContentRuleList` chặn http/https/file, `loadHTMLString(_, baseURL: nil)`, message `biproRendered/biproError/biproSelect`, gọi lại `update` khi dữ liệu/kích thước đổi, quá 5 s → lỗi khung, khung lỗi AXID `bipro.cv.host.error`) trong `Sources/BIPro/Visuals/Custom/CustomVisualHostView.swift`
- [X] T024 [US1] Tin cậy theo máy: `PBIVizTrustStore.trustedGUIDs` trong `UserDefaults` (không ghi vào tệp), khung "Tin cậy và chạy" (`bipro.cv.host.trust`) khi gói chưa tin cậy; `AppPreferences.skipCustomVisualCaution` — trong `Sources/BIPro/Visuals/Custom/PBIVizBridge.swift` và `Sources/BIPro/Settings/AppPreferences.swift`
- [X] T025 [US1] Nhánh visual tuỳ biến (`workspace.customVisuals[visual.type] != nil`) trong `Sources/BIPro/Report/LiveVisual.swift` và `Sources/BIPro/Report/ReportCanvas.swift`: truy vấn qua `CustomVisualQueryAdapter` → `VisualDataLoader` → encoder → host; GUID chỉ có trong `publicCustomVisuals` → khung giữ chỗ "Visual từ AppSource chưa hỗ trợ"; mapping chưa hỗ trợ → thông báo trong khung
- [X] T026 [US1] Chọn điểm → lọc chéo (FR-006). Test trước trong `Tests/BIProTests/PhaseP2/CustomVisualInteractionTests.swift`: gửi `biproSelect` chỉ số danh mục 0 → visual cột cùng trang nhận bộ lọc chéo đúng giá trị danh mục; gửi `clear` → bỏ lọc. Cài đặt: message `biproSelect` (chỉ số danh mục) → `ReportInteraction` như chọn điểm trên biểu đồ cột, trong `Sources/BIPro/Visuals/Custom/CustomVisualHostView.swift` và `Sources/BIPro/Report/ReportInteraction.swift`
- [X] T027 [US1] `DocumentState+CustomVisuals`: `beginImportCustomVisual()` (hộp cảnh báo song ngữ theo ảnh `vm/01-caution-import-custom-visual.png`, ô "Không hiện lại hộp này", nút Import/Cancel → `NSOpenPanel` lọc `.pbiviz`), `importCustomVisual(from:)` (lỗi rõ ràng theo `PBIVizError`, thông báo thành công `bipro.cv.importSuccess` theo `vm/02-import-successful.png`, nhập lại cùng guid thì thay gói và mọi visual đang dùng gói đó tạo lại host với JS mới `[SUY ĐOÁN]`), `insertCustomVisual(guid:)` (visual 300×300, `queryState` khoá theo vai trò) trong `Sources/BIPro/DocumentState+CustomVisuals.swift`
- [X] T028 [US1] Ribbon Home ▸ "More visuals" (menu, chỉ mục "From my files", không AppSource) trong `Sources/BIPro/Shell/Ribbon/Catalog+Home.swift`, `Sources/BIPro/Shell/Ribbon/Catalog+Insert.swift`, `Sources/BIPro/Shell/Ribbon/RibbonCommandID.swift`
- [X] T029 [US1] Hàng visual tuỳ biến dưới thư viện (biểu tượng `iconBase64`, tooltip `displayName`, AXID `bipro.vis.custom.<guid>`), bấm → `insertCustomVisual`; pane Build hiện một ô cho mỗi `dataRoles` theo `displayName`, chặn thêm trường vượt `conditions.max` của vai trò — trong `Sources/BIPro/Panes/ReportPanes.swift` và `Sources/BIPro/Panes/VisualCatalog.swift` (`wells(for:)`)
- [X] T030 [US1] Gỡ đường nhập cũ `importCustomVisualPBIViz` trong `Sources/BIPro/Export/DocumentState+Export.swift`, nối nút cũ (nếu còn) sang `beginImportCustomVisual()`
- [X] T031 [US1] UI test nhóm `phasep`: More visuals ▸ From my files → hộp cảnh báo → Cancel không đổi gì; nhập `biproProbe.pbiviz` (đường dẫn qua biến môi trường test, bỏ qua NSOpenPanel) → hàng `bipro.vis.custom.<guid>` hiện → bấm → khung `bipro.cv.host` có mặt — trong `UITests/BIProUITests/Areas/PhasePCompletionTests.swift` (lớp `PhasePCompletionTests`, nhóm `phasep` trong `UITests/groups.txt`); dòng COVERAGE chuyển sang covered

**Điểm kiểm**: `swift test --filter "PBIViz|CustomVisual"` qua; tay trong app: SC-001.

---

## Phase 4: US2 — Dự án `.pbip` (P2)

**Mục tiêu**: mở trực tiếp, ⌘S ghi về thư mục theo cấu trúc Desktop, banner thay đổi ngoài.

**Kiểm độc lập**: mở `pbip-desktop/cvproj.pbip` → đủ mô hình (SC-003); đổi tên trang, ⌘S → Desktop mở lại không lỗi; sửa `page.json` từ ngoài → banner ≤ 10 s.

### Test (viết trước)

- [X] T032 [P] [US2] Test `PBIPReader.read` trên `pbip-desktop/cvproj.pbip`: `reportFiles` gồm `definition/**` và `CustomVisuals/**`, không gồm `.pbi/`, `.platform`, `definition.pbir`; `tmdlFiles` đủ; `cacheABF` có và `DataModelStream.detect` nhận ra; `reportPlatform.logicalId` đọc được; `unmanaged` gồm `.pbi/editorSettings.json` — trong `Tests/PBIXKitTests/PBIPProjectTests.swift`
- [X] T033 [P] [US2] Test `PBIPWriter.write`: thư mục mới → có `.gitignore` (2 dòng như Desktop), `.platform` hai phía (giữ `logicalId` cũ, UUID mới nếu chưa có), `.pbip`/`definition.pbir`/`definition.pbism` không có `$schema`, pbism `version: "4.2"`, TMDL tách tệp; ghi đè dự án có sẵn → tệp không quản lý (`.pbi/*`, `diagramLayout.json`) giữ nguyên byte, `.gitignore` sẵn có không bị đổi, trang bị xoá khỏi `reportFiles` thì thư mục trang bị xoá; mỗi tệp ghi qua tệp tạm rồi đổi tên — trong `Tests/PBIXKitTests/PBIPProjectTests.swift`
- [X] T034 [P] [US2] Test `PBIPOpener.open`: (a) `pbip-desktop` có `cache.abf` → bảng/cột/measure/quan hệ khớp TMDL (SC-003), custom visual nhận ra; (b) chép dự án, xoá `.pbi/` → vẫn đủ mô hình (đường `ModelBuilder`); (c) sửa một measure trong TMDL của bản chép có cache → biểu thức mới được dùng; (d) xoá thư mục `cvproj.SemanticModel/` hoặc sửa `definition.pbir` trỏ sai → `PBIPOpener` ném lỗi có tên đường dẫn thiếu, không trả workspace nửa chừng; (e) đo thời gian mở (a) < 3 s ở bản release (mục tiêu hiệu năng plan) — trong `Tests/BIProTests/PhaseP2/PBIPOpenerTests.swift`
- [X] T035 [P] [US2] Test `PBIPFileWatcher`: sửa nội dung `definition/pages/<id>/page.json` có sẵn → `onChange` trong ≤ 10 s (SC-006); thay đổi trong `.pbi/` hoặc tệp ẩn → không gọi; 10 lần `saveToPBIPProject` liên tiếp → 0 lần `pbipHasExternalChanges` (vân tay) — trong `Tests/BIProTests/PhaseP2/PBIPWatcherTests.swift`
- [X] T036 [P] [US2] Test vòng lưu: mở `pbip-desktop` (chép), đổi tên trang, `saveToPBIPProject()` → không tạo `.pbix`, `page.json` có tên mới, các tệp còn lại không đổi byte ngoài phần bị sửa; `applyExternalPBIPChanges()` khi không có thay đổi chưa lưu → tải lại thấy thay đổi ngoài; khi có thay đổi chưa lưu → cần xác nhận (hàm hỏi tiêm được trong test) — trong `Tests/BIProTests/PhaseP2/PBIPRoundTripTests.swift`

### Cài đặt

- [X] T037 [US2] Viết lại `PBIPProject`/`PBIPReader`/`PBIPWriter` theo data-model và QUAN-SAT §2.2, bỏ `PBIPDocument`/`$schema`/pbism `4.0`, trong `Sources/PBIXKit/PBIP/PBIPPackage.swift`
- [X] T038 [US2] Tạo `PBIPOpener.open(pbipURL:)`: có `cacheABF` → dựng archive `.pbix` trong bộ nhớ (DataModel = cache, Report từ `reportFiles`), `Workspace(data:)`, rồi áp TMDL khác cache qua đường `applyTMDL`/`TMDLParser.edits`; không cache → `ModelDefinition(tmdl:)` + `ModelBuilder` (research R1) — trong `Sources/BIPro/Shell/PBIPOpener.swift`
- [X] T039 [US2] UTType `com.microsoft.powerbi.pbip` (đuôi `pbip`, conforms `public.json`) và `PBIXDocument.Content { case pbix(Workspace), pbipManifest(Data) }`; closure `DocumentGroup` dựng workspace dự án qua `PBIPOpener` khi `fileURL` là `.pbip`, lỗi → view báo lỗi trong cửa sổ — trong `Sources/BIPro/App.swift`
- [X] T040 [P] [US2] Khai báo `.pbip` và `.pbit` trong `CFBundleDocumentTypes` + `UTImportedTypeDeclarations` của `scripts/build-app.sh`
- [X] T041 [US2] Viết lại `PBIPFileWatcher` trên FSEvents (`kFSEventStreamCreateFlagFileEvents | NoDefer`, độ trễ 1 s, gốc dự án, bỏ `.pbi/` và tệp ẩn, so vân tay đường dẫn → kích thước/mtime/SHA-256) trong `Sources/BIPro/Shell/PBIPFileWatcher.swift`
- [X] T042 [US2] Tạo `DocumentState+PBIP`: gắn dự án (`pbipProjectURL`, `pbipFingerprint`, tiêu đề cửa sổ "<tên> (dự án Power BI)" `[SUY ĐOÁN]` theo FR-010), `saveToPBIPProject()` (dựng `PBIPProject` từ archive hiện tại + `workspace.tmdlDocuments`, `PBIPWriter.write`, chụp vân tay; xoá `cache.abf` cũ khi mô hình đổi `[SUY ĐOÁN]`), `applyExternalPBIPChanges()` (hỏi nếu có thay đổi chưa lưu, tải lại tại chỗ giữ trang đang xem nếu còn) trong `Sources/BIPro/DocumentState+PBIP.swift`; chuyển các trường dự án cũ khỏi `Sources/BIPro/DocumentState.swift`
- [X] T043 [US2] ⌘S khi gắn dự án → `saveToPBIPProject()`; "Lưu thành" cho chọn `.pbix` / `.pbit` / `.pbip` (FR-011). Test trước trong `Tests/BIProTests/PhaseP2/SaveAsFormatTests.swift`: từ Nhom6 (chép tạm) lưu thành từng kiểu → `.pbix` mở lại được, `.pbit` đọc được bằng `PBITPackage` (không có `DataModel`), `.pbip` đọc được bằng `PBIPReader` và tài liệu chuyển sang gắn dự án. Cài đặt trong `Sources/BIPro/Report/Edit/DocumentActions.swift` (và `SaveCommands`)
- [X] T044 [US2] Banner theo Desktop (research R9): biểu tượng cảnh báo, câu song ngữ, nút "Áp dụng thay đổi bên ngoài" (`bipro.pbip.reloadBanner.apply`) và ✕ (`.dismiss`) trong `Sources/BIPro/Report/ReportWorkspace.swift`
- [X] T045 [US2] Gỡ `importPBIPProject` (ghi `.pbix` tạm, mất TMDL), `attachPBIPProject`/`reloadFromPBIPProject` cũ; `exportPBIPProject` dùng `PBIPWriter` mới — trong `Sources/BIPro/Export/DocumentState+Export.swift` và `Sources/BIPro/Shell/BackstageView.swift`
- [X] T046 [US2] UI test nhóm `phasep`: mở `.pbip` (chép tạm) → sửa `page.json` từ test → banner `bipro.pbip.reloadBanner` hiện → bấm apply → tên trang mới hiện — trong `UITests/BIProUITests/Areas/PhasePCompletionTests.swift`; COVERAGE covered

**Điểm kiểm**: `swift test --filter "PBIP"` qua.

---

## Phase 5: US3 — Mẫu `.pbit` có tham số (P3)

**Mục tiêu**: hộp hỏi như Desktop, Load nạp dữ liệu, mở tài liệu chưa đặt tên.

**Kiểm độc lập**: mở `dot4-desktop.pbit`, chọn 200/North, Load → 3 bảng khớp `dot4-golden/*.tsv`.

### Test (viết trước)

- [X] T047 [P] [US3] Test `PBITPackage` đọc tham số `dot4-desktop.pbit`: thứ tự như mẫu; `pMinAmount` `type = number`, `defaultValue = "100"`, `allowedValues = ["50","100","200"]`, `isRequired = true`; `pRegion` `defaultValue == nil` (không phải "null", SC-007); mô tả đọc được — trong `Tests/PBIXKitTests/PBITParameterTests.swift`
- [X] T048 [P] [US3] Test `PBITParameterInjector.inject`: văn bản có ngoặc kép và `"` được nhân đôi, số dạng invariant (`200`, `1.5`), ngày `#date(2026, 12, 7)`, logic `true/false`; giữ nguyên phần ` meta [...]`; tham số bắt buộc trống → lỗi chỉ tên tham số; giá trị không đổi được sang kiểu → lỗi — trong `Tests/PBIXKitTests/PBITParameterTests.swift`
- [X] T049 [P] [US3] Test golden SC-005 (`BIPRO_HEAVY=1`): Load `dot4-desktop.pbit` với `pMinAmount = 200`, `pRegion = North` qua `ModelBuilder` → số dòng và từng giá trị của 3 bảng khớp `docs/phase-p-evidence/vm/dot4-golden/*.tsv` theo quy tắc so khớp `docs/PHASE_B_PLAN.md` §5.3; tài liệu kết quả không có `fileURL` — trong `Tests/BIProTests/PhaseP2/PBITLoadGoldenTests.swift`

### Cài đặt

- [X] T050 [US3] Mở rộng `PBITParameterSpec` (`type: MParamType`, `isRequired`, `defaultValue: String?` "không lấy `null` trước `meta`", `allowedValues: [String]?`) và phân tích bản ghi `meta [...]`; `PBITParameterInjector.inject(values:specs:into:)` tiêm literal đúng kiểu — trong `Sources/PBIXKit/PBIT/PBITPackage.swift`
- [X] T051 [US3] Viết lại hộp hỏi theo ảnh `vm/06-pbit-parameter-prompt.png`: tiêu đề = tên mẫu, một dòng mỗi tham số (nhãn + biểu tượng ⓘ có tooltip mô tả, AXID `bipro.pbit.parameterPrompt.param.<tên>`), `Picker` cho tham số có danh sách, ô nhập theo kiểu cho tham số khác, nút Load (mặc định) và Cancel; chặn Load khi bắt buộc trống/sai kiểu và chỉ ra tham số — trong `Sources/BIPro/Shell/PBITParameterSheet.swift`
- [X] T052 [US3] Load: tiêm tham số → `ModelDefinition(tomJSON:)` → `ModelBuilder.build` (tiến trình qua `RefreshProgressState`) → mở cửa sổ tài liệu mới chưa đặt tên (lưu lần đầu hỏi nơi lưu, FR-018); Cancel → không mở gì; gỡ `importPBITTemplate`/`completePBITImport`/`openPBITPackage` cũ — trong `Sources/BIPro/Export/DocumentState+Export.swift` và `Sources/BIPro/Shell/ShellView.swift`
- [X] T053 [US3] Mở `.pbit` từ Finder/hộp Open theo research R12: UTType `com.microsoft.powerbi.pbit` trong `PBIXDocument.readableContentTypes`, `PBIXDocument.Content.pbitTemplate(Data)`; cửa sổ của `.pbit` chỉ hiện hộp hỏi; Load → ghi `.pbix` đã dựng bằng `UntitledDocuments.create(data:)` (mở rộng hàm có sẵn) rồi `NSDocumentController.openDocument`, đóng cửa sổ `.pbit`; Cancel → đóng cửa sổ — trong `Sources/BIPro/App.swift` và `Sources/BIPro/Shell/UntitledDocuments.swift`
- [X] T054 [US3] `exportPBITTemplate` ghi tham số giữ nguyên bản ghi `meta [...]` và `Version`/`DataModelSchema` UTF-16LE không BOM như Desktop (QUAN-SAT §3.1); test vòng ghi → đọc lại trong `Tests/PBIXKitTests/PBITParameterTests.swift`, sửa trong `Sources/BIPro/Export/DocumentState+Export.swift`
- [X] T055 [US3] UI test nhóm `phasep`: mở `.pbit` → hộp `bipro.pbit.parameterPrompt` hiện, `pRegion` trống (không "null"), Cancel không mở tài liệu; chọn 200 + nhập North → Load → canvas có visual — trong `UITests/BIProUITests/Areas/PhasePCompletionTests.swift`; COVERAGE covered

**Điểm kiểm**: `swift test --filter "PBIT"` và golden T049 qua.

---

## Phase 6: US4 — Cổng thật 0.5.1 (P4)

**Mục tiêu**: Desktop 2.160 và PowerPoint mở mọi tệp do BI Pro tạo, không lỗi.

- [X] T056 [US4] Mở rộng `PhasePGateTests` (`BIPRO_P_GATE=1`) ghi `build/p-out/gate/`: `cv-bipro.pbix` (Nhom6 + `biproProbe` gán trường), `pbip/` (chép `pbip-desktop`, đổi tên trang, có custom visual, lưu bằng BI Pro), `pbip-nocache/` (bỏ `.pbi/`, mở và lưu), `dot4-loaded.pbix` (Load 200/North rồi lưu), `dot4-bipro.pbit` (xuất lại mẫu), `Nhom6_work.pptx`, và `CHECKLIST.md` (mỗi tệp: cách mở, điều cần thấy, ô Đạt/Lỗi) — trong `Tests/BIProTests/PhaseP/PhasePGateTests.swift`
- [X] T057 [US4] Build release + ký: `zsh scripts/build-app.sh release`, `codesign --verify --deep --strict "build/BI Pro.app"`; `zsh scripts/ui-test.sh --group phasep` qua; tay trong app: SC-001 (< 1 phút từ From my files tới visual vẽ dữ liệu)
- [X] T058 [US4] PowerPoint Mac: mở `build/p-out/gate/Nhom6_work.pptx` → không hộp Repair, đủ slide, có ghi chú (SC-008); ảnh `docs/phase-p-evidence/gate/pptx.png`
- [X] T059 [US4] Desktop 2.160 trên VM theo `CHECKLIST.md`: mở từng tệp, ghi Đạt/Lỗi, ảnh cắt che tên tài khoản vào `docs/phase-p-evidence/gate/`; kiểm các điểm `[SUY ĐOÁN]` (nhập lại cùng guid, gỡ gói khi xoá visual cuối, xoá `cache.abf` cũ, tiêu đề cửa sổ dự án) và ghi kết quả vào `QUAN-SAT.md`; dọn thư mục VM (SC-002)
- [X] T060 [US4] Sửa lỗi cổng (nếu có) theo `/diagnosing-bugs`, chạy lại mục lỗi tới khi 100% Đạt

---

## Phase 7: Hoàn thiện

- [X] T061 Toàn bộ test thường `swift test --no-parallel`, golden nặng (`BIPRO_HEAVY=1 … --filter "Nhom6|ORA|VIS"` + T049), `swift build` 0 cảnh báo, `python3 scripts/ui_coverage.py check` 0 pending (SC-009)
- [X] T062 [P] Song ngữ: rà mọi chuỗi mới qua `bi(_:_:)`/`L10n` (FR-020) trong các tệp đã sửa
- [X] T063 Tài liệu: `docs/PHASE_P_TASKS.md` đánh dấu P3-01/P3-03/P4-01 xong kèm commit; `docs/STATE.md` (0.5.1 Beta, số đo); `docs/HISTORY.md` (nhật ký đợt); bump version 0.5.1 trong `scripts/build-app.sh`
- [X] T064 Review: `/speckit-converge` rồi `/code-review`; sửa phát hiện; báo người dùng để quyết định commit

---

## Phụ thuộc

- Phase 1 → Phase 2 → (US3, US2 không cache). US1 chỉ cần Phase 1 (không cần ModelBuilder).
- US2 phần custom visual trong dự án (T034 mục a, T036) cần T016–T019 của US1.
- US4 cần US1–US3 xong.
- Trong mỗi câu chuyện: test → PBIXKit → BIPro lõi → UI → UI test.
- **Thứ tự làm (chốt, theo plan):** Phase 1 → Phase 2 → US3 → US1 → US2 → US4 → Phase 7.

## Làm song song

- Phase 2: T004 ∥ T005; sau T006: T007.
- US1: T010–T015 song song; T016 ∥ T017 ∥ T020 ∥ T021.
- US2: T032–T036 song song; T040 song song với mọi việc.
- US3: T047 ∥ T048 ∥ T049.
- T002 (VM) song song với mọi việc Phase 2.

## Chiến lược

1. Phase 2 + US3 trước: `.pbit` là phần nhỏ nhất dùng `ModelBuilder`, kiểm sớm bộ dựng bằng golden SC-005 trước khi US2 phụ thuộc vào nó.
2. US1 (ưu tiên cao nhất về giá trị) ngay sau; không phụ thuộc `ModelBuilder` nên không bị chặn nếu US3 có lỗi golden.
3. US2 cuối (cần cả `ModelBuilder` và phần lưu gói của US1).
4. Cổng US4 một lần cho cả bộ tệp; lỗi cổng sửa trong T060.

## Phase 8: Convergence

- [X] T065 Đối chiếu cách Desktop dùng `cache.abf` khi mở `pbip-desktop` (Desktop: Financials BLANK, dải "incomplete or no data"; BI Pro: đọc dữ liệu cache) và làm `PBIPOpener` theo quy tắc quan sát được, trong `Sources/BIPro/Shell/PBIPOpener.swift` per FR-010/SC-002 (contradicts)
- [X] T066 Cho `VertiPaqWriter` lưu được bảng 0 dòng (lấy mẫu Desktop trước) để `.pbip` không cache có truy vấn rỗng mở được, trong `Sources/PBIXKit/Writing/VertiPaqWriter.swift` per FR-010 (partial)
- [X] T067 Kiểm trên Desktop 2.160 ba điểm `[SUY ĐOÁN]`: nhập lại cùng guid, gỡ gói khi xoá visual cuối, tiêu đề cửa sổ dự án; ghi vào `docs/phase-p-evidence/QUAN-SAT.md` per T059/SC-002 (partial)
- [X] T068 Ghi quyết định "lưu dự án ghi `cache.abf` mới từ `DataModel` thay vì xoá" (Desktop đọc được, cổng T059) vào `specs/022-p-hoan-thien-phase-p/research.md` hoặc quay về xoá cache per T042 (contradicts)
- [X] T069 Bấm tay SC-001 trong app (From my files → visual vẽ dữ liệu) và ghi thời gian vào `docs/phase-p-evidence/gate/KET-QUA.md` per SC-001/T057 (partial)

## Phase 9: Convergence

- [X] T070 Gắn mã `bipro.*` cho hộp "Dự án đã thay đổi bên ngoài BI Pro" (⌘S, `Sources/BIPro/Report/Edit/DocumentActions.swift`) và hộp cảnh báo phần dự án chưa áp dụng được (`Sources/BIPro/DocumentState+PBIP.swift`), thêm dòng vào `docs/ui-test/COVERAGE.tsv` và hợp đồng mã per FR-020 (partial)
- [X] T071 Ghi ba hành vi chưa quan sát trên Desktop ([SUY ĐOÁN]: ⌘S khi thư mục dự án đổi ngoài, cảnh báo TMDL chưa áp dụng khi mở, Lưu bản sao `.pbip` không gắn tài liệu) vào `docs/phase-p-evidence/QUAN-SAT.md` per Constitution (Power BI Desktop là golden) (partial)
