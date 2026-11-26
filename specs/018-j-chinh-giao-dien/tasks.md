# Tasks: Phase J — Chỉnh giao diện theo phản hồi dùng thử

**Đầu vào**: `specs/018-j-chinh-giao-dien/` (spec.md, plan.md, research.md R1–R10, data-model.md, contracts/ui-contracts.md, quickstart.md)

**Test**: có (spec FR-019 yêu cầu ca UI test cho mỗi story; CLAUDE.md yêu cầu `/tdd`): mỗi story viết test đỏ trước rồi mới sửa code.

**Định dạng**: `- [ ] T### [P?] [US?] Mô tả kèm đường dẫn`. `[P]` = chạy song song được (khác tệp, không phụ thuộc việc chưa xong).

Đường dẫn gốc: `Sources/BIPro/` (app), `Sources/PBIXKit/` (đọc/ghi tệp), `Tests/BIProTests/PhaseJ/` (unit test mới), `Tests/PBIXKitTests/` , `UITests/BIProUITests/Areas/` (XCUITest).

---

## Phase 1: Setup

- [x] T001 Lập `docs/phase-j-ownership.tsv` (định dạng như `docs/phase-h-ownership.tsv`) theo bảng gói J1–J6 trong `plan.md`; chạy `zsh scripts/check-ownership.sh` nếu script hỗ trợ phase J.
- [x] T002 [P] Thêm nhóm `phasej` vào `UITests/groups.txt` (các lớp `PhaseJ*Tests`), tạo thư mục `Tests/BIProTests/PhaseJ/` và `docs/phase-j-evidence/after/` (ảnh sau khi làm).

## Phase 2: Nền tảng (chặn mọi story)

- [x] T003 Thêm các mã ở `contracts/ui-contracts.md` §1 vào `Sources/BIPro/DesignSystem/AccessibilityID.swift` (`needDataBanner`, `needDataBannerClose`, `pqTab(_:)`, `pqCommand(_:)`, `pqQueriesCollapse`, `pqSettingsClose`, `pqFormulaBarExpand`, `pqStatusLeft/Right`, `modelLine(...)`, `modelCardRow(table:column:)`), chép sang `UITests/BIProUITests/Support/IDs.swift` và thêm dòng vào `specs/017-i-ui-test-xcode/contracts/accessibility-identifiers.md`.
- [x] T004 [P] Viết test đỏ `Tests/BIProTests/PhaseJ/HoverStyleTests.swift`: `HoverStyle` có `.fill(radius:)`, `.outline`, `.row`; `DS.Palette.hoverFill`/`hoverStroke` khác nhau giữa Light và Dark (resolve qua `NSAppearance`).
- [x] T005 Thêm token `hoverFill`, `hoverStroke`, `diagramHeader` vào `Sources/BIPro/DesignSystem/Tokens.swift` và tạo `Sources/BIPro/DesignSystem/Hover.swift` (`HoverStyle`, `View.biHover(_:)` dùng `.onHover` + `@Environment(\.isEnabled)`, `BIPlainButtonStyle(hover:)`) theo `contracts/ui-contracts.md` §2; T004 xanh.

**Mốc**: AXID và bộ hover sẵn; code mới ở US1–US6 dùng `BIPlainButtonStyle` ngay từ đầu.

---

## Phase 3: US1 — Báo cáo trống: thêm visual là thấy visual, có viền (P1) 🎯 MVP

**Mục tiêu**: FR-001, FR-001a, FR-002–FR-004. **Kiểm độc lập**: Blank report → bấm biểu đồ cột → visual có viền xám, màn "Add data" ẩn, có dải "Cần dữ liệu…".

### Test (đỏ trước)

- [x] T006 [P] [US1] `Tests/PBIXKitTests/NewVisualBorderTests.swift`: `PBIRNewVisual.makeJSON` cho `clusteredColumnChart`, `slicer`, `tableEx` có `visual.visualContainerObjects.border[0].properties.show` = Literal `true` và `color` = `'#B3B3B3'` (data-model §1); cho `textbox`, `shape`, `image`, `actionButton`, `pageNavigator`, `bookmarkNavigator` thì **không** có khối `border`.
- [x] T007 [P] [US1] `Tests/BIProTests/PhaseJ/AddDataVisibilityTests.swift`: `AddDataPanel.isShown` đúng ở 4 trạng thái (chưa bảng/chưa visual → hiện; chưa bảng/có visual → ẩn; có bảng → ẩn; xoá visual cuối → hiện lại); `NeedDataBanner.isShown` theo data-model §2, đóng rồi thì ẩn, mở tệp khác thì đặt lại. Tạo visual bằng API thật của `DocumentState`/`LayoutEditor` (không mock).
- [x] T008 [P] [US1] `Tests/BIProTests/PhaseJ/PastedVisualBorderTests.swift`: cắt/dán và nhân bản visual giữ nguyên khối `border` của nguồn (có viền → có; không viền → không); visual có sẵn khi mở `SyntheticReport` không bị thêm viền; `RoundTripUnchangedTests` vẫn qua.
- [x] T009 [US1] XCUITest `UITests/BIProUITests/Areas/PhaseJBlankReportTests.swift` (UI-J-001…003): Start ▸ Blank report, bấm `bipro.vis.gallery.clusteredColumnChart` → `bipro.report.addData*` biến mất, `bipro.report.needDataBanner` hiện, bấm ✕ thì mất; xoá visual (Delete) → màn Add data hiện lại; Format pane của visual mới có Visual border bật.

### Cài đặt

- [x] T010 [US1] `Sources/PBIXKit/Writing/PBIRNewVisual.swift`: thêm `visualContainerObjects.border` (show + color `#B3B3B3`) vào nhánh `default` của `makeJSON` (không chạm các nhánh textbox/shape/image/nút); ghi `[SUY ĐOÁN]` về khoá màu cho tới cổng VM T013. T006 xanh.
- [x] T011 [US1] `Sources/BIPro/Report/AddDataPanel.swift`: `isShown` thêm điều kiện trang hiện tại chưa có visual (đọc qua `state.page`/`state.layout`, giữ `_ = state.modelVersion` để vẽ lại); thêm `needDataBannerDismissed` vào `Sources/BIPro/DocumentState+Report.swift` (đặt lại khi mở tệp). T007 phần Add data xanh.
- [x] T012 [US1] Tạo `Sources/BIPro/Report/NeedDataBanner.swift` (dải thông tin song ngữ "Cần dữ liệu để dựng visual. Chọn Lấy dữ liệu để thêm." / "You need data to build a visual. Select Get Data to add some.", biểu tượng ⓘ, nút ✕ `BIPlainButtonStyle`, mã T003) và gắn ở đầu khung trang trong `Sources/BIPro/Report/ReportWorkspace.swift`. T007, T008, T009 xanh.
- [x] T013 [US1] Cổng VM (người dùng đã cho phép lái VM cho Phase J): tạo tệp từ BI Pro (Enter Data 1 bảng + biểu đồ cột có trường), mở trong Power BI Desktop: visual có viền, Format ▸ General ▸ Effects ▸ Visual border = On. Nếu Desktop bỏ qua viền: bật viền tay trong Desktop, lưu, đọc `visual.json` bằng `pbix-dump` rồi sửa T010 theo đúng khoá Desktop ghi. Ảnh đã cắt tên tài khoản vào `docs/phase-j-evidence/vm-j/gate-border.png`; dọn VM (tắt Desktop, xoá thư mục thử). Bỏ `[SUY ĐOÁN]` ở T010 khi khớp.
- [x] T014 [US1] Sổ phủ `docs/ui-test/COVERAGE.tsv`: thêm `area need-data-banner`, `area visual-border-default` trỏ UI-J-001…003; `python3 scripts/ui_coverage.py check`.

**Mốc**: US1 chạy độc lập; `zsh scripts/ui-test.sh --only PhaseJBlankReportTests` qua.

---

## Phase 4: US2 — Power Query Editor lớn và giống Power BI (P1)

**Mục tiêu**: FR-005–FR-008. **Kiểm độc lập**: Nhom6 ▸ Transform data → sheet 87–93% cửa sổ; 6 tab đúng nhóm/thứ tự ảnh Power BI.

### Test (đỏ trước)

- [x] T015 [P] [US2] `Tests/BIProTests/PhaseJ/PQRibbonCatalogTests.swift`: catalog có đúng 6 tab theo thứ tự Home, Transform, Add Column, View, Tools, Help; tiêu đề nhóm mỗi tab đúng thứ tự spec ("Quan sát Power BI"); mỗi `QueryRibbonCommand.allCases` xuất hiện ít nhất một lần (trực tiếp hay trong menu) trừ danh sách ngoại lệ có lý do; mục không có lệnh đều có `disabledReason` vi+en; `id` duy nhất.
- [x] T016 [P] [US2] `Tests/BIProTests/PhaseJ/QueryEditorSizeTests.swift`: hàm thuần `QueryEditorSizing.size(for: windowSize)` = 90% mỗi chiều, không dưới 990×612 (đổi khi cài đặt: sàn 1000×640 cũ vượt 93% ở cửa sổ nhỏ nhất, trái SC-002); kiểm 1100×680, 1600×1000, 2560×1440.
- [x] T017 [US2] XCUITest `UITests/BIProUITests/Areas/PhaseJPowerQueryTests.swift` (UI-J-010…013): mở Nhom6 ▸ Transform data; khung sheet / khung cửa sổ chính trong [0,87; 0,93] cả hai chiều; bấm 6 tab `bipro.pq.tab.*`, mỗi tab có đủ nhãn nhóm; nút vô hiệu (Run R script, Start Diagnostics, Documentation) `isEnabled == false` và tooltip khớp (dùng `tooltip(of:)`); `bipro.pq.queries.collapse`, `bipro.pq.settings.close`, `bipro.pq.formulabar.expand` có tác dụng; thanh trạng thái có "COLUMNS" và "PREVIEW DOWNLOADED AT".

### Cài đặt

- [x] T018 [US2] Thêm `.tools`, `.help` vào `QueryRibbonTab` (tiêu đề vi/en) trong `Sources/BIPro/Query/Editor/QueryRibbonCommand.swift`.
- [x] T019 [US2] Tạo `Sources/BIPro/Query/Editor/PQRibbonCatalog.swift` theo data-model §3: khai báo đủ nhóm/mục của 6 tab như spec; ánh xạ lệnh BI Pro (ví dụ Home ▸ Reduce Rows ▸ Keep Rows ⌄ = `keepTopRows`; Remove Rows ⌄ = `removeTopRows`, `removeDuplicates`; Transform ▸ Any Column ▸ Data Type ⌄ = `changeType*`; Text Column ▸ Format ⌄ = `format*`, Extract ⌄ = `extract*`; Date & Time ▸ Date ⌄ = `date*`; Add Column ▸ Index Column ⌄ = `addIndexColumnFrom0/1`, Custom Column = `addCustomColumn`, Extract ⌄ = `addExtract*`, Date ⌄ = `addDate*`); nút không có lệnh BI Pro (Diagnose Step, Start/Stop Diagnostics, Diagnostic Options, Run R/Python script, Column From Examples, Invoke Custom Function, Statistics/Standard/Scientific/Trigonometry/Rounding/Information, Time/Duration, Parse, Combine Files, Data source settings, Manage Parameters, Export query results, Always allow, cả tab Help) xám + lý do song ngữ. Ghi bảng ánh xạ lệnh cũ → vị trí mới ở đầu tệp. T015 xanh.
- [x] T020 [US2] Viết lại `Sources/BIPro/Query/Editor/QueryRibbonView.swift` vẽ từ `PQRibbonCatalog` (nút lớn: biểu tượng trên, chữ 2 dòng, `⌄` khi có menu; cột nút nhỏ 3 hàng; nhãn nhóm ở đáy; đường kẻ dọc giữa nhóm; nền trắng bo góc như ảnh); mỗi nút `BIPlainButtonStyle` + mã `bipro.pq.cmd.<id>`, mỗi tab `bipro.pq.tab.<tab>`; giữ popover/sheet hiện có (Merge, Append, Group By, Custom Column, Dependencies, Advanced Editor) qua cùng hàm xử lý trong `QueryEditorWindow.swift`.
- [x] T021 [US2] Tab View trong catalog nối toggle sẵn có của `Sources/BIPro/Query/Editor/QueryEditorWindow.swift` (Query Settings, Formula Bar, Column quality/distribution/profile; mặc định theo ảnh Power BI: Query Settings ☑, Formula Bar ☑, ba ô Column ☐), Monospaced và Show whitespace: làm nếu `PreviewGridView` hỗ trợ được trong ≤ 1 giờ, không thì xám + lý do; Go to Column xám + lý do nếu chưa có.
- [x] T022 [US2] Khung Power Query theo ảnh: `Sources/BIPro/Query/Editor/QueryListView.swift` tiêu đề "Queries [n]" + nút `<` thu gọn; `FormulaBarView.swift` thêm ✕ ✓ *fx* đúng thứ tự và nút `⌄` mở rộng; `QueryEditorWindow.swift` Query Settings có ✕ (PROPERTIES: Name, All Properties xám; APPLIED STEPS); thanh trạng thái hai đầu ("N COLUMNS, M ROWS · Column profiling based on top 1000 rows" / "PREVIEW DOWNLOADED AT <giờ>", song ngữ); `PreviewGridView.swift` có số dòng bên trái và biểu tượng kiểu ở tiêu đề cột (thêm phần nào còn thiếu).
- [x] T023 [US2] Cỡ sheet: tạo `QueryEditorSizing` (cùng tệp `QueryEditorWindow.swift` hoặc tệp nhỏ riêng), `Sources/BIPro/Shell/ShellView.swift` đọc cỡ cửa sổ bằng `GeometryReader` vào `state.windowSize` và đặt `.frame(width:height:)` cho sheet Power Query (bỏ `idealWidth 1280/idealHeight 800`). T016, T017 xanh.
- [x] T024 [US2] Chạy lại ca Power Query cũ `zsh scripts/ui-test.sh --only PowerQueryTests` (UI-PQ-001…008) và sửa định vị phần tử trong test nếu chỉ đổi chỗ (không đổi ý nghĩa ca); mở rộng `RibbonBilingualTests` (hoặc thêm `Tests/BIProTests/PhaseJ/PQRibbonBilingualTests.swift`) kiểm mọi tiêu đề/tooltip catalog có cả vi và en.
- [x] T025 [US2] Sổ phủ: một dòng `pqribbon` cho mỗi mục catalog (bật → `covered` UI-J-011/ca PQ cũ; vô hiệu → `disabled-by-design` kiểm tooltip UI-J-012); cập nhật `scripts/ui_coverage.py` nếu cần nhận kind `pqribbon`; `check` qua.

### Phản hồi sau khi dùng thử US2 (2026-11-26)

- [x] T056 [US2] `QueryEditorSizing` 97% (sàn 1067×660): sửa `Tests/BIProTests/PhaseJ/QueryEditorSizeTests.swift` (đỏ) rồi mã; UI-J-010 kiểm [0,95; 0,99].
- [x] T057 [US2] Ribbon Power Query không cuộn ngang: test đỏ `Tests/BIProTests/PhaseJ/PQRibbonDensityTests.swift` (bề rộng giảm dần theo mức; mức gọn nhất của mọi tab vừa cửa sổ nhỏ nhất), `PQRibbonDensity` + `ViewThatFits` trong `QueryRibbonView.swift`; UI-J-011 kiểm mọi nút nằm trong sheet.
- [x] T058 [US2] Thanh tiêu đề Power Query ≤ 30 pt, khung Queries và Query Settings hẹp lại (`QueryEditorWindow.swift`, `QueryListView.swift`, `AppliedStepsView.swift`).

**Mốc**: US1 + US2 xong (MVP P1). Cho người dùng xem ảnh Power Query cạnh ảnh Power BI trước khi sang P2.

---

## Phase 5: US3 — Table view: chữ nằm giữa dòng (P2)

**Mục tiêu**: FR-009. **Kiểm độc lập**: đo khung chữ của ô.

- [x] T026 [P] [US3] Test đỏ `Tests/BIProTests/PhaseJ/VCenteredCellTests.swift`: `VCenteredTextFieldCell.titleRect(forBounds:)` trong khung cao 22, 24, 30 pt với font 12 pt: khoảng trên − khoảng dưới ≤ 1 pt; căn ngang giữ `.left`/`.right` như cấu hình.
- [x] T027 [US3] Tạo `Sources/BIPro/Table/VCenteredTextFieldCell.swift` (ghi đè `titleRect(forBounds:)`, `drawInterior(withFrame:in:)`, và `select/edit(withFrame:…)` nếu ô sửa được) và dùng trong `GridTableView`/`Self.cell(alignment:color:)` ở `Sources/BIPro/Table/TableWorkspace.swift` cho cột số dòng và mọi cột dữ liệu. T026 xanh; `GridAccessibilityTests` vẫn qua.
- [x] T028 [US3] XCUITest thêm vào `UITests/BIProUITests/Areas/TableViewTests.swift` (UI-J-020): mở Nhom6 ▸ Table view ▸ Dim_Trans_Type, ảnh một ô qua `XCUIElement.screenshot()`, tìm hàng pixel chữ đầu/cuối, chênh khoảng trên/dưới ≤ 2 px (@2x); sổ phủ `area table-cell-vcenter`.

---

## Phase 6: US5 — Sơ đồ quan hệ kiểu dbdiagram (P2)

**Mục tiêu**: FR-013–FR-016. **Kiểm độc lập**: Model view Nhom6 so ảnh `docs/phase-j-evidence/dbdiagram/`.

### Test (đỏ trước)

- [x] T029 [P] [US5] `Tests/BIProTests/PhaseJ/DiagramRouteTests.swift`: `DiagramRoute.points(...)` (data-model §4): bảng đích bên phải → điểm đầu ở cạnh phải dòng nguồn, điểm cuối cạnh trái dòng đích, mọi đoạn ngang/dọc; bảng đích bên trái → ngược lại; hai thẻ chồng theo chiều ngang → vòng ra cùng phía; hai quan hệ chung cột nguồn → cùng `trunkX`.
- [x] T030 [P] [US5] `Tests/BIProTests/PhaseJ/DiagramMarkerTests.swift`: ánh xạ cardinality → marker hai đầu (`ManyToOne` → `o<` / `|`, `OneToOne` → `|`/`|`, `ManyToMany` → `o<`/`o<`); `crossFilteringBehavior == 2` → có huy hiệu `⇄`; không hoạt động → nét đứt; nhãn hover `1` / `0..*`; kiểu dữ liệu hiển thị theo tên TMDL.
- [x] T031 [US5] XCUITest `UITests/BIProUITests/Areas/PhaseJModelDiagramTests.swift` (UI-J-030…032): Nhom6 ▸ Model view: mỗi `bipro.model.table.*` có dòng `bipro.model.card.<table>.row.<col>` kèm chữ kiểu dữ liệu; rê chuột vào một `bipro.model.line.*` thì nhãn `1` và `0..*` hiện; bấm chọn mở bảng thuộc tính như cũ; chạy lại `ModelViewTests`, `ModelMoreTests` (kéo thẻ, kéo cột tạo quan hệ, Esc đổi tên bố cục) phải qua.

### Cài đặt

- [x] T032 [US5] Tạo `Sources/BIPro/Model/Diagram/DiagramRoute.swift` (hàm thuần lộ trình vuông góc bo góc 4 pt, đoạn thoát 24 pt, trục chung theo cột nguồn) và `DiagramMarkers.swift` (ánh xạ marker/nhãn/kiểu dữ liệu). T029, T030 xanh.
- [x] T033 [US5] Tạo `Sources/BIPro/Model/Diagram/DiagramTableCard.swift` thay `TableCard` trong `Sources/BIPro/Model/ModelWorkspace.swift`: đầu thẻ 32 pt `DS.Palette.diagramHeader` + biểu tượng bảng + tên trắng đậm + menu `…`; dòng 28 pt tên (khoá in đậm + `key`/`link`) và kiểu dữ liệu đơn cách bên phải, nhãn `DAX` cho cột tính toán, ẩn cột thì mờ + `eye.slash`; tên bảng/cột dài cắt "…" kèm tooltip tên đầy đủ; measure sau đường kẻ; hover dòng nền `selectionSoft`, hover thẻ viền màu nhấn; giữ `onDrag`/`onDrop` tạo quan hệ và mã `bipro.model.table.*`; thêm mã dòng T003.
- [x] T034 [US5] Tạo `Sources/BIPro/Model/Diagram/DiagramLine.swift` thay `RelationshipLine`: vẽ theo `DiagramRoute`, nét xám 1 pt (đứt khi không hoạt động), marker `|` và `o<` bằng `Path`, huy hiệu `⇄` giữa trục khi lọc hai chiều; hover/chọn: màu nhấn 2 pt + nhãn `1`/`0..*` + báo thẻ tô hai dòng cột; vùng bấm 12 pt; giữ tooltip chiều lọc và hành vi chọn/mở `RelationshipPanel`; mã `bipro.model.line.*`.
- [x] T035 [US5] Nối vào `Sources/BIPro/Model/ModelWorkspace.swift` (trạng thái hover quan hệ/thẻ, toạ độ dòng cột theo 28 pt), kiểm Dark mode và `DotGrid`; T031 xanh; ảnh Model view Nhom6 Light/Dark vào `docs/phase-j-evidence/after/model-*.png`; sổ phủ `area model-diagram`.

---

## Phase 7: US6 — Đổi cỡ cửa sổ dễ và bố cục không vỡ (P2)

**Mục tiêu**: FR-017, FR-018. **Kiểm độc lập**: viền có con trỏ đổi cỡ; 3 cỡ × 5 workspace × 2 ngôn ngữ không đè.

- [x] T036 [US6] Chẩn đoán con trỏ đổi cỡ (`/diagnosing-bugs`, research R8): tái hiện bằng `cliclick m:` tới 4 viền + 4 góc của cửa sổ BI Pro và `screencapture -C -R` vùng nhỏ quanh con trỏ (báo người dùng trước vì chuột di chuyển); thử loại trừ từng giả thuyết (a) view sát mép đặt con trỏ, (b) `WindowDragGesture` ở `Sources/BIPro/Shell/TitleBar.swift`, (c) trạng thái cửa sổ; ghi nguyên nhân + bằng chứng vào `research.md` R8.
- [x] T037 (Không tái hiện được lỗi; người dùng chọn nới dải bắt chuột 6 pt: `Shell/WindowEdgeResize.swift`, test `WindowEdgeResizeTests`, UI-J-042/043; sổ phủ `covered`.) [US6] Sửa đúng nguyên nhân T036 (ví dụ chừa dải 4 pt sát mép không đặt cursor rect / không `NSCursor.set()`, hoặc giới hạn vùng `WindowDragGesture`) trong tệp liên quan (`Sources/BIPro/App.swift`, `Shell/TitleBar.swift`, `Report/Edit/EditCanvasOverlay.swift`…); thêm unit test nếu điều kiện tách được thành hàm thuần; kiểm lại bằng cách của T036; sổ phủ `area window-resize-cursor` = `exempt` (XCUITest không đọc con trỏ) kèm bước kiểm tay ở `quickstart.md`.
- [x] T038 [P] [US6] Test đỏ `Tests/BIProTests/PhaseJ/RibbonDensityTests.swift`: với catalog Report Home, bề rộng cần cho `.regular` > `.compact` > `.iconOnly`; ở `.iconOnly` mọi mục có tooltip và `accessibilityLabel` bằng nhãn; mã `bipro.ribbon.cmd.*` không đổi giữa các mức.
- [x] T039 [US6] `Sources/BIPro/Shell/Ribbon/RibbonItemViews.swift` + `RibbonView.swift`: thêm `RibbonDensity` (contracts §3), mục lớn ở `.compact` vẽ như mục nhỏ (biểu tượng 16 + chữ 1 dòng, xếp 3 hàng), `.iconOnly` chỉ biểu tượng; `RibbonView` chọn bằng `ViewThatFits(in: .horizontal)` rồi mới cuộn ngang. T038 xanh; `RibbonSweepTests` không đổi số nút tìm được.
- [x] T040 [US6] `Sources/BIPro/Shell/TitleBar.swift`: ô Search `minWidth 160 … maxWidth 340`; tên tệp + trạng thái `lineLimit(1)`, `truncationMode(.middle)`, ẩn chữ "Unsaved changes"/"Chưa lưu" khi hẹp (giữ chấm); `Sources/BIPro/Shell/ShellView.swift` bỏ `minWidth: 1000…` trùng (một nguồn 1100×680 ở `App.swift`).
- [x] T041 [US6] Rà co giãn: `Shell/StatusBar.swift`, `Shell/StatusLine.swift`, `Report/PageTabs*`, đầu các pane trong `Sources/BIPro/Panes/`, `Report/AddDataPanel.swift` (4 ô co theo bề rộng), `Shell/Rail.swift`: chữ `lineLimit(1)` + "…", không khung cứng gây tràn; chụp 5 workspace ở 1100×680 Việt/Anh để tìm chỗ đè còn sót và sửa.
- [x] T042 [US6] XCUITest `UITests/BIProUITests/Areas/PhaseJWindowLayoutTests.swift` (UI-J-040): đặt cửa sổ 1100×680, 1440×900, toàn màn hình (đổi cỡ bằng kéo góc `XCUICoordinate` hoặc menu Window ▸ Zoom); ở mỗi cỡ × 5 workspace × vi/en: khung các con trực tiếp của `bipro.ribbon.panel` và thanh tiêu đề không giao nhau, nằm trong khung cha; lưu ảnh vào `docs/phase-j-evidence/after/layout-*.png`; sổ phủ `area window-layout-sizes`.

---

## Phase 8: US4 — Hover trên mọi chỗ bấm được (P2, làm cuối vì chạm nhiều tệp)

**Mục tiêu**: FR-010–FR-012. **Kiểm độc lập**: `HoverCoverageTests` = 0 chỗ thiếu; UI test rê chuột đổi pixel.

- [x] T043 [US4] Test đỏ `Tests/BIProTests/PhaseJ/HoverCoverageTests.swift`: quét `Sources/BIPro/**/*.swift`, đếm `.buttonStyle(.plain)`, `.buttonStyle(.borderless)`, `.buttonStyle(PlainButtonStyle())`, `.onTapGesture` không có `biHover`/`BIPlainButtonStyle` trong cùng biểu thức (cửa sổ 6 dòng) và không có `// biHover-exempt: <lý do>` → phải bằng 0; in danh sách tệp:dòng khi trượt (hiện ~225 chỗ).
- [x] T044 [US4] Ribbon + thanh tiêu đề + Rail + thanh đáy: `Shell/Ribbon/RibbonItemViews.swift` (nút lớn, nút nhỏ, `RibbonMenuButton`: `.fill(radius: 4)`, vô hiệu không hover), `Shell/TitleBar.swift`, `Shell/Rail.swift`, `Shell/StatusBar.swift`, `Shell/StatusLine.swift`, tab Ribbon trong `RibbonView.swift`.
- [x] T045 [US4] Pane Visualizations: ô 39 visual và ô "More visuals" `.outline` (khung vuông xám 1 px như ảnh `04`) trong `Sources/BIPro/Panes/` (tệp lưới visual), nút tab pane, nút thu gọn pane, Filters/Format/Data pane (mục cây `.row`), `LeftContextMenu.swift` (đã có hover: đổi sang `biHover(.row)` cho nhất quán).
- [x] T046 [US4] Canvas: visual không chọn khi rê → viền `hoverStroke` mờ 1 px + hiện thanh tiêu đề visual (Filter, Focus mode, More options) như ảnh `06`, trong `Sources/BIPro/Report/ReportCanvas.swift` / `Report/Edit/EditCanvasOverlay.swift`; không đè viền chọn; không chạy khi xuất PDF/PNG (`isExporting`). (Làm viền theo FR-011; thanh tiêu đề visual Filter/Focus/More **không thêm** vì BI Pro chưa có các tính năng đó.)
- [x] T047 [US4] Các workspace còn lại: Report (tab trang `PageTabs`, `AddDataPanel` ô), Table (`TableWorkspace` tiêu đề cột, thanh công thức), Model (`DiagramTableCard` menu, tab bố cục), DAX/TMDL (`QueryTabBar`, `QueryToolbar`, `CodeActionBar`), Power Query (`QueryListView`, `AppliedStepsView`, `NavigatorTreeView`), Start/Backstage/Options/Recent (`StartScreen`, `BackstageView`, `OptionsDialog`, `RecentFilesList`), hộp thoại (Get Data, Enter Data, Manage relationships/roles, Quick measure, Conditional formatting, Theme picker, Export). Mỗi tệp: thay kiểu nút, chạy `swift build`.
- [x] T048 [US4] Chỗ cố ý không hover (nền canvas bắt cú bấm bỏ chọn, vùng kéo, nút ẩn giữ phím tắt `Button("").hidden()`) gắn `// biHover-exempt: <lý do>`; T043 xanh.
- [x] T049 [US4] XCUITest `UITests/BIProUITests/Areas/PhaseJHoverTests.swift` (UI-J-050…052): ảnh nút Ribbon bật (Home ▸ Enter data), ô visual, visual trên canvas, mục Rail trước/sau `hover()`: khác pixel ở vùng nền; nút vô hiệu (Publish) trước/sau giống nhau; chạy ở Light và Dark. Sổ phủ `area hover`.

---

## Phase 9: Hoàn thiện và kiểm chéo

- [x] T050 `swift build` và `swift test --no-parallel` qua toàn bộ (≥ 2578 + test mới); `RoundTripUnchangedTests` qua.
- [x] T051 (Người dùng quyết định 2026-11-26: chỉ test phần thay đổi. `--full` dừng giữa chừng, `--audit` không chạy.) `zsh scripts/build-app.sh`; `zsh scripts/ui-test.sh --group phasej`, `--smoke` (thêm UI-J-001, UI-J-010 vào `UITests/smoke.txt`, vẫn < 5 phút), `--full` qua; `--audit` một lượt (Ribbon + visual đổi kiểu nút).
- [x] T052 `python3 scripts/ui_coverage.py check --final` qua (không còn `pending`), cập nhật `docs/ui-test/COVERAGE-REPORT.md` (`zsh scripts/ui-coverage.sh report`).
- [x] T053 [P] Golden nặng `BIPRO_HEAVY=1 swift test -c release -Xswiftc -enable-testing --scratch-path .build-1a-rel --filter "Nhom6|ORA|VIS"` qua (không đổi số liệu).
- [x] T054 Bằng chứng `docs/phase-j-evidence/after/`: ảnh trước/sau 6 việc (Light + Dark một số màn), Power Query 6 tab cạnh ảnh Power BI; checklist kiểm tay cho người dùng theo `quickstart.md` (con trỏ đổi cỡ, hover, sơ đồ) tại `docs/phase-j-evidence/CHECKLIST.md`.
- [x] T055 (2026-11-26: review mức medium 8 điểm, sửa 6, 1 không tái hiện (hover kẹt, giữ UI-J-053), còn lại là STATE.md; converge thêm Phase 10.) Cập nhật `docs/STATE.md` (Phase J xong, lệnh, quyết định) và memory dự án; chạy `/code-review` rồi `/speckit-converge`.

---

## Phụ thuộc

- Phase 1 → Phase 2 → các story. T003, T005 chặn mọi story (AXID, `BIPlainButtonStyle`).
- US1 (P1) và US2 (P1) độc lập nhau; làm US1 trước (MVP).
- US3 và US5 độc lập, làm song song được sau Phase 2.
- US6: T040 sửa `ShellView.swift` sau T023 (US2) để tránh xung đột tệp.
- US4 (Phase 8) sau US1, US2, US3, US5, US6 vì chạm hầu hết tệp giao diện.
- Phase 9 sau tất cả.

## Song song

- Phase 2: T004 ‖ T003.
- US1: T006 ‖ T007 ‖ T008 (khác tệp test).
- US2: T015 ‖ T016.
- Sau Phase 2: chuỗi US3 (T026–T028) ‖ chuỗi US5 (T029–T035).
- US5: T029 ‖ T030.

## Chiến lược

1. MVP = Phase 1–3 (US1) + cổng VM viền (T013): dừng cho người dùng xem.
2. Thêm US2 (Power Query) → người dùng so ảnh với Power BI.
3. US3 + US5 song song → US6 → US4 cuối → Phase 9.

## Phase 10: Convergence

- [x] T059 [US2] Thêm ca UI test mở Power Query Editor ở cửa sổ nhỏ nhất và toàn màn hình: sheet chiếm 95–99% mỗi chiều và mọi nút của 6 tab nằm trọn trong sheet, trong `UITests/BIProUITests/Areas/PhaseJPowerQueryTests.swift` per SC-002, SC-002a (partial)
- [x] T060 [US4] Ghi danh sách rà hover (chỗ bấm được theo tệp, chỗ miễn kèm lý do) vào `docs/phase-j-evidence/hover-audit.md` per SC-005 (partial)
- [x] T061 [P] Sửa `contracts/ui-contracts.md` §3 và `research.md` R9: Ribbon chọn phương án bằng `FittingVariants` thay `ViewThatFits` (chậm khoảng 25 lần) per plan: R9 Ribbon co giãn (contradicts)
