# Research: Phase L — Hoàn thiện Thanh Ribbon Chính (REA + Đối chiếu kiến trúc)

**Thư mục**: `specs/019-l-hoan-thien-ribbon` | **Ngày**: 2026-11-30 | **Spec**: [spec.md](spec.md)

Tài liệu ghi lại các quyết định kỹ thuật trọng yếu (R1–R12) và kế hoạch trích xuất **REA** từ Power BI Desktop `2.160.1151.0` (`C:\ProgramFiles\WindowsApps\Microsoft.MicrosoftPowerBIDesktop_2.160.1151.0_x64__8wekyb3d8bbwe`) trước khi port trực tiếp sang macOS (Swift 6 / SwiftUI / AppKit).

---

## R1 — Quy trình trích xuất REA chuẩn từ Power BI Desktop 2.160.1151.0

- **Đường dẫn nguồn trên VM**: `C:\Program Files\WindowsApps\Microsoft.MicrosoftPowerBIDesktop_2.160.1151.0_x64__8wekyb3d8bbwe\bin` (dự phòng `C:\ProgramFiles\...` như `build/k-out/dot2-rea/copy_dlls.ps1`).
- **Thư mục đích cục bộ trên Mac**: `build/l-out/rea/` (chỉ đọc từ VM sang thư mục build tạm, không cam kết nhị phân vào git).
- **Công cụ REA ngoại tuyến trên Mac**: `rea-agents` (`inspect-managed-artifact`, `inspect-managed-members`, trích xuất `ManifestResource` JS/JSON/CSS trực tiếp từ PE/CLI).
- **Nhóm nhị phân / gói tài nguyên cần trích theo từng đợt**:
  - **Đợt 1–2**: `Microsoft.PowerBI.Client.Windows.dll`, `Microsoft.PowerBI.ExploreHost.dll`, `Microsoft.AnalysisServices.Tabular.dll`, gói web client (`bin\pbi.client.resources` / `*.min.js` hoặc embedded resources) để lấy danh sách preset `PageSize`, cấu trúc JSON `objects.background`/`outspace`, schema `Theme` (`dataColors`, `textClasses`, `visualStyles`) và quy tắc `TMDL` indent/blank-line.
  - **Đợt 3**: gói JS/JSON PBIR visual authoring của `actionButton` (`icon.shapeType`, `visualLink.type` cho 10 nút), `shape` (`tileShape` cho 23 hình khối), `syncGroup` của Sync Slicers, và trạng thái `Pause visuals` / `Apply all slicers`.
  - **Đợt 4**: `Microsoft.AnalysisServices.Tabular.dll`, `Microsoft.PowerBI.Modeling.*.dll` để lấy chính xác `ExtendedProperty` / `groupingBehavior` (Data Groups & Binning), mẫu DAX sinh ra của What-if (`GENERATESERIES`/`SELECTEDVALUE`) & Fields Parameter (`NAMEOF`, `PBI_ParameterMetadata`), và cấu trúc `CalculationGroup` + `CalculationItem` (`Ordinal`, `Expression`, `FormatStringExpression`) trong TOM/TMDL/Metadata.
  - **Đợt 5**: gói visual authoring + `ExploreHost` cho `sparkline` projection trong Table/Matrix, danh sách chữ ký hàm cửa sổ Visual Calculations (`RUNNINGSUM`, `MOVINGAVERAGE`, `PREVIOUS`, `NEXT`, `FIRST`, `LAST`, `INDEX`, `RANGE`, `COLLAPSE`, `EXPAND`, `ISATLEVEL`), PBIR schema của `decompositionTreeVisual`, `qnaVisual`/`narrative`, `keyExplainerVisual`, `mobileState`, và `anomalies` object trên Line Chart.
- **Quy tắc bằng chứng**: Mọi chi tiết thu được từ REA lưu vào `docs/phase-l-evidence/dot<N>/QUAN-SAT.md`. Điều chưa trích được ở bước này ghi rõ `[SUY ĐOÁN]` và bắt buộc thay bằng bằng chứng REA ở đầu mỗi đợt trước khi viết code.

---

## R2 — Gỡ 25 mục đám mây / Windows / tab Help khỏi thanh Ribbon chính

- **Vấn đề**: Hiện tại `RibbonCatalog` có 135 lệnh lá, trong đó 27 mục là `.unsupported`. Người dùng đã chốt giữ 2 mục cục bộ khả thi (`mobileLayout`, `findAnomalies`) và gỡ 25 mục còn lại (gồm cả tab `Help`) để thanh Ribbon sạch 100% nút dùng được.
- **Quyết định**:
  - Gỡ `.help` khỏi `RibbonCatalog.tabs(mode:visualSelected:)` trên cả 5 workspace (`report`, `table`, `model`, `daxQuery`, `tmdl`).
  - Chuyển **About BI Pro** (`showAboutPopover` / `NSApp.orderFrontStandardAboutPanel`) và **Guided learning** (`AppPreferences.shared.requestShowOnboarding()`) vào menu ứng dụng macOS `BI Pro` (`Sources/BIPro/App.swift` — `CommandGroup`).
  - Gỡ 15 mục đám mây/web-link còn lại khỏi `Catalog+Home.swift`, `Catalog+Insert.swift`, `Catalog+Modeling.swift`, `Catalog+Design.swift`, `Catalog+Code.swift`; gỡ `Cut`/`Paste` khỏi `tableHome` (lưới Table view chỉ đọc).
  - Cập nhật `RibbonCatalogTests`, `RibbonTabsTests`, `RibbonAvailabilityTests`, `RibbonCommandID` và `docs/ui-test/COVERAGE.tsv` đồng bộ.
  - **Hiến pháp**: Ghi nhận sửa đổi nhỏ cho `constitution.md` (v1.4.0) phản ánh quyết định của người dùng ngày 2026-11-30 (gỡ nút AI/cloud/Help trên Ribbon chính và Power Query thay vì giữ xám).

---

## R3 — Chia sẻ lịch sử nguồn gần đây (`Recent sources`) giữa Ribbon Home và Power Query

- **Hiện trạng**: Phase K6-03 đã có `RecentQuerySource` trên `QueryEditorState` + `RecentSourcesDialog`.
- **Quyết định**: Nâng kho lưu trữ `RecentQuerySource` lên một store dùng chung (`RecentSourceStore`, lưu JSON trong `AppPreferences` / `UserDefaults` không chứa mật khẩu). Cả `DocumentState+GetData.swift` (khi mở CSV/Excel/JSON/Parquet/SQLite/PostgreSQL từ Ribbon Home) và `QueryEditorState` (khi mở trong Power Query) đều ghi/đọc cùng kho này. Popover `Home ▸ Recent sources` hiển thị danh sách tối đa 15 nguồn mới nhất, bấm chọn mở ngay luồng nạp hoặc cảnh báo + nút gỡ nếu tệp không còn tồn tại.

---

## R4 — `Gridlines`, `Lock objects`, `Switch to next level` & `Drill through`

- **`Gridlines`**: Lưu `showGridlines: Bool` trong `AppPreferences` (thuần tuỳ chọn giao diện người dùng, không ghi vào `.pbix` để bảo toàn bất biến byte). Vẽ lưới chấm/đường mờ cách đều `gridSize` (mặc định 8–16 pt, khớp `snapToGrid`) ngay trong `ReportCanvas` khi `editMode == true && !isExporting`.
- **`Lock objects`**: Lưu cờ `isObjectsLocked: Bool` trên `LayoutEditor` (hoặc `DocumentState`). Khi bật: `EditCanvasOverlay` tắt kéo/đổi cỡ/xoá visual bằng chuột và phím Delete, vẫn cho chọn visual để xem định dạng/dữ liệu.
- **`Switch to next level`**: Tách rõ 2 hành vi trên `ReportInteraction`:
  - `expandNextLevel` (đã có): giữ cấp cha + mở rộng cấp con (`Year · Quarter`).
  - `switchToNextLevel` (mới): dịch chỉ số cấp hiển thị sang cấp kế tiếp độc lập (`Quarter` không ghép `Year`), đặt lại về cấp 0 khi `drillUp`.
- **`Drill through`**: `RibbonMenus` dựng menu động từ `state.drillThroughTargets(for: visual)` (tái sử dụng logic nhận diện trang đích drill-through đang có ở menu chuột phải của `ReportCanvas`), giúp người dùng kích hoạt thẳng từ thanh Ribbon.

---

## R5 — Trình soạn thảo DAX Query & TMDL (`Find`, `Replace`, `Command palette`, `Cut/Copy/Paste`, `TMDL Format`)

- **Hiện trạng**: `DAXQueryWorkspace` dùng `CodeEditor.swift` (`NSTextView` bọc `NSViewRepresentable`); `TMDLWorkspace` dùng `PlainCodeEditor.swift` (`NSTextView`).
- **Quyết định**:
  - Xây dựng một `CodeFindReplaceState` + `CodeFindReplaceBar` dùng chung cho cả 2 editor (phím tắt `⌘F` mở Find, `⌥⌘F` mở Find & Replace, hỗ trợ Find Next/Prev, Match Case, Replace, Replace All, đếm `i / N`, highlight tất cả khớp, hỗ trợ Undo của `NSTextView`).
  - `Command palette`: kích hoạt trực tiếp `showCommandPalette = true` (thanh tìm kiếm lệnh `⌘K` đã có trên `TitleBar`).
  - `TMDL Cut/Copy/Paste`: gửi selector chuẩn AppKit (`NSText.cut(_:)`, `copy(_:)`, `paste(_:)`) tới `NSTextView` đang giữ tài liệu TMDL (hoặc thao tác trực tiếp trên binding văn bản nếu chưa focus).
  - `TMDLFormatter`: bộ chuẩn hoá thuần Swift không phụ thuộc ngoài: chuẩn hoá thụt lề bằng tab (`\t`), loại khoảng trắng cuối dòng, chuẩn hoá dòng trống giữa các khối `table`/`measure`/`column`/`relationship`, giữ nguyên văn nội dung chuỗi đa dòng và biểu thức DAX sau `=` / ```` ``` ```` — kiểm bằng test round-trip trên toàn bộ tệp TMDL mẫu.

---

## R6 — Tab Design (`Page size`, `Page background`, `Wallpaper`, `Customize theme`, `Theme gallery`)

- **Hiện trạng**: `PBIRPagePatch.swift` & `LayoutEditor+Format.swift` đã hỗ trợ đọc/ghi thuộc tính trang; `ThemeCatalog.swift` & `ThemePickerPopover.swift` đã có 6 preset cơ bản và import JSON theme.
- **Quyết định**:
  - `Page size`, `Page background`, `Wallpaper`: dựng 3 popover gọn mở trực tiếp từ Ribbon Design, gọi thẳng các lệnh chỉnh sửa có Undo trên `LayoutEditor` / `DocumentState` để đồng bộ tức thì 2 chiều với `FormatPane` và ghi chuẩn PBIR `page.json` (`width`, `height`, `displayOption`, `objects.background`, `objects.outspace`).
  - `Customize theme`: sheet trực quan 4 tab (**Màu sắc**, **Văn bản**, **Visual**, **Trang**) biên tập `CustomThemeSpec`, xuất sang JSON chuẩn Power BI Theme (`name`, `dataColors`, `background`, `foreground`, `tableAccent`, `textClasses`, `visualStyles`) và áp dụng qua cơ chế nhúng `RegisteredResources` hiện có (`PBIRResourcePatch`).
  - `Theme gallery`: mở rộng `ThemeCatalog` lên ≥ 16 chủ đề dựng sẵn chuẩn Power BI Desktop (đối chiếu bảng màu hex qua REA) + khu vực **Chủ đề của tôi** lưu tệp `.json` tại `~/Library/Application Support/BIPro/Themes/`.

---

## R7 — 10 `Buttons ▾` và 23 `Shapes ▾` chuẩn PBIR 2.14.0

- **Vấn đề**: Hiện tại `PBIRNewVisual` chỉ tạo được 3 hình (`rectangle`, `oval`, `line`) và 3 nút (`actionButton` blank, `pageNavigator`, `bookmarkNavigator`).
- **Quyết định**:
  - Trích xuất bảng ánh xạ chính xác từ REA Desktop 2.160:
    - 23 `tileShape` strings của visual `shape` (vẽ bằng `ShapePathBuilder` dùng SwiftUI `Path` chuẩn tỷ lệ, giữ góc bo/vát sạch khi kéo giãn kích thước).
    - 10 cấu hình preset của `actionButton` (`icon.shapeType` + `visualLink.type`: `Back`, `Bookmark`, `PageNavigation`, `ApplyAllSlicers`, `ClearAllSlicers`, `Reset`, `WebUrl`/none cho `Information`/`Help`/`RightArrow`).
  - Cài đặt thực thi hành động thật trong `ReportInteraction` khi bấm nút ở chế độ Xem (hoặc `⌘+Click` ở chế độ Sửa, kèm tooltip `"⌘+bấm để chạy hành động"` giống `Ctrl+Click` trên Desktop).

---

## R8 — Tab `Optimize` (`Pause visuals`, `Apply all slicers`, `Optimization presets`) & `Sync slicers`

- **`Pause visuals`**: Thêm cờ `isVisualsPaused: Bool` trên `ReportInteraction` / `DocumentState`. Khi `true`, `LiveVisual` giữ nguyên `DataView` đang có và không phát truy vấn DAX mới khi thay đổi bộ lọc/trường; hiển thị dải banner đầu canvas `"Visuals đang tạm dừng"` với nút **Làm mới visual** (chạy 1 lần khi vẫn pause) và **Tiếp tục**.
- **`Apply all slicers`**: Khi trang có ít nhất 1 visual `actionButton` mang hành động `ApplyAllSlicers` (hoặc chế độ preset `Query reduction` bật tuỳ chọn này), thao tác chọn trên slicer ghi vào `pendingSlicerFilters` và hiện huy hiệu chờ trên slicer; bấm nút **Apply all slicers** mới hợp nhất vào `activeFilters` và chạy DAX 1 lần; bấm **Clear all slicers** xoá sạch cả `pendingSlicerFilters` lẫn `activeFilters` của trang.
- **`Sync slicers`**: Đọc/ghi thuộc tính `syncGroup: { groupName, fieldChanges, filterChanges }` trên `visual.json` chuẩn PBIR. Thêm `SyncSlicersPane` (cột phải, mở từ `View ▸ Sync slicers`) hiển thị bảng ma trận trang với 2 cột tick **Đồng bộ** / **Hiển thị** và ô tên nhóm nâng cao. Khi bộ lọc slicer thay đổi, tự lan truyền tới mọi trang chia sẻ cùng `syncGroup.groupName` (khi `filterChanges == true`).

---

## R9 — Modeling nâng cao (`Data groups`, `New parameter`, `Calculation group`, `Refresh Schema/Data`)

- **`Data groups / Binning`**:
  - Kiểm chứng qua REA TOM `ExtendedProperty` / `groupingBehavior` của Desktop 2.160.
  - Tạo cột tính toán nhóm có cấu trúc rõ ràng trong `ModelEditor`:
    - Kiểu **List**: sinh biểu thức `SWITCH([Col], ... , "Other")` (hoặc `BLANK()`).
    - Kiểu **Bin** (số/ngày): sinh biểu thức `FLOOR([Col], binSize)` / phân khoảng đều theo `binCount` với biên kiểm tra chia cho `0`.
- **`New parameter`**:
  - **Numeric range (What-if)**: tạo bảng tính toán `GENERATESERIES(min, max, step)` + measure `SELECTEDVALUE('Param'[Param], default)` + tuỳ chọn tự chèn slicer lên trang hiện tại.
  - **Fields parameter**: tạo bảng tính toán chuẩn Desktop chứa 3 cột `(DisplayName, NAMEOF('Table'[ColOrMeasure]), Ordinal)` kèm metadata `PBI_ParameterMetadata` (xác minh bằng REA) + mở rộng `VisualDataLoader` để khi một field well trỏ vào cột Fields parameter, tự giải mã sang trường đang được chọn bởi slicer!
- **`Calculation group`**:
  - Bổ sung mô hình `CalculationGroup` + `CalculationItem` (`name`, `ordinal`, `expression`, `formatStringExpression`) vào `PBIXKit` (`MetadataWriter`, `TMDL`, `ModelMetadata`) và `DAXEngine` (`SELECTEDMEASURE()`, `SELECTEDMEASURENAME()`, `ISSELECTEDMEASURE()`).
  - Giao diện quản lý trong `ModelWorkspace` / `ModelTree` (tạo mới từ `Model Home ▸ Calculation group`, thêm/sửa/xoá/đổi thứ tự `Ordinal` các Calculation Item).
- **`Refresh ▾` (`Schema` / `Data`)**:
  - `Schema`: chạy đánh giá giới hạn dòng nhỏ (`rowLimit = 100`) của `RefreshCoordinator` để cập nhật danh sách/kiểu cột mà không nạp toàn bộ triệu dòng.
  - `Data`: nạp lại dữ liệu cho các cột khớp lược đồ hiện tại, báo lỗi rõ nếu nguồn đổi cấu trúc cột mà chưa làm mới Schema.

---

## R10 — `Add a sparkline` & `New visual calculation`

- **`Add a sparkline`**:
  - Lưu projection sparkline trên `TableVisual` / `MatrixVisual` chuẩn PBIR (`sparkline` measure + X-axis group, tối đa 5 sparkline mỗi visual).
  - `VisualDataLoader` chạy truy vấn gom nhóm theo `(rowKey, xAxis)` và truyền chuỗi điểm vào ô bảng/ma trận; vẽ mini line/column chart sắc nét bằng SwiftUI `Canvas`/`Path` với tuỳ chọn tô điểm `min`/`max`/`first`/`last`.
- **`New visual calculation`**:
  - Kiến trúc 2 tầng tách bạch (khớp Desktop 2.160):
    1. Tầng truy vấn lấy `DataView` ma trận/bảng cơ sở từ `DAXEngine`.
    2. Tầng `VisualCalculationEvaluator` (thuần Swift, chạy trực tiếp trên `DataView`) phân tích và tính các hàm cửa sổ: `RUNNINGSUM`, `MOVINGAVERAGE`, `PREVIOUS`, `NEXT`, `FIRST`, `LAST`, `INDEX`, `RANGE`, `COLLAPSE`, `EXPAND`, `ISATLEVEL`, cùng biểu thức số học/IF/DIVIDE cơ bản trên các cột `[TênCột]` có mặt trong visual.
  - Giao diện chỉnh sửa: chế độ focus tách đôi (trên: visual + thanh công thức `fx`, dưới: ma trận dữ liệu kết quả để kiểm tra từng ô), hỗ trợ ẩn/hiện trường gốc như Desktop.

---

## R11 — 3 Visual phân tích ngoại tuyến (`Decomposition tree`, `Narrative`, `Key influencers`)

- **`Decomposition tree`**:
  - Hỗ trợ 2 well: `Analyze` (1 measure/cột tổng hợp) và `Explain by` (nhiều cột chiều).
  - Khi người dùng bấm `+` ở nút gốc/nút con, cho chọn 1 chiều cụ thể hoặc **High value** / **Low value** (tự quét các chiều còn lại, chọn chiều có giá trị lớn nhất/nhỏ nhất tại nhánh đó). Vẽ cây ngang bằng SwiftUI với đường nối Bézier mềm và thanh tiến độ tỷ lệ.
- **`Narrative` (Smart narrative)**:
  - Đọc tóm tắt các `DataView` đang hiện trên trang hiện tại để tự sinh đoạn văn bản thống kê song ngữ (tổng, trung bình, đỉnh/đáy, chênh lệch % theo thời gian).
  - Hỗ trợ định dạng Rich/Markdown cơ bản và chèn **Dynamic value** (biểu thức DAX đơn giản đánh giá trực tiếp qua `DAXEngine` theo ngữ cảnh bộ lọc trang hiện tại).
- **`Key influencers`**:
  - 2 well: `Analyze` (cột mục tiêu số hoặc phân loại) và `Explain by` (nhiều cột giải thích).
  - Thuật toán thống kê ngoại tuyến (Swift thuần, dùng `Accelerate` nếu cần): tính trung bình toàn cục vs trung bình từng phân khúc `(column = value)`, kiểm định độ tin cậy theo kích thước mẫu (tránh nhiễu mẫu quá nhỏ), xếp hạng các yếu tố làm tăng/giảm mạnh nhất (hệ số chênh lệch / tỷ lệ khả dĩ). Vẽ bố cục 2 cột chuẩn Desktop: trái là danh sách yếu tố + bong bóng hệ số tác động, phải là biểu đồ cột so sánh phân khúc đang chọn với đường trung bình.

---

## R12 — `Mobile layout` & `Find anomalies`

- **`Mobile layout`**:
  - Chế độ hiển thị riêng trên `ReportWorkspace` khi bật `View ▸ Mobile layout`: khung điện thoại dọc chuẩn `320×568` chia lưới ô kéo thả ở giữa, cột phải liệt kê toàn bộ visual của trang (những visual chưa đặt lên bản di động có thể kéo thả vào; bấm ✕ gỡ khỏi bản di động mà không xoá visual bản Desktop).
  - Lưu tách biệt `mobileState` (toạ độ lưới di động) vào `page.json` / `visual.json` chuẩn PBIR (đối chiếu key chính xác bằng REA Desktop 2.160), đảm bảo bố cục Desktop không bị ảnh hưởng 1 pixel nào.
- **`Find anomalies`**:
  - Kích hoạt từ `Data / Drill ▸ Find anomalies` (hoặc `AnalyticsPane`) khi đang chọn `Line chart` có trục X liên tục (ngày/số) với `n ≥ 4` điểm.
  - Thuật toán ngoại tuyến: phân tách xu hướng trượt (moving median / LOESS cục bộ) + tính biên kỳ vọng bằng **IQR / MAD-based Z-score** điều khiển trực tiếp bởi thanh trượt **Sensitivity (0–100%)** (độ nhạy càng cao thì biên kỳ vọng càng hẹp).
  - Vẽ dải kỳ vọng bán trong suốt và chấm nổi bật các điểm vượt ngưỡng trên `CartesianChart`; bấm vào một điểm bất thường mở popover giải thích: giá trị thực tế, khoảng kỳ vọng `[min, max]`, độ lệch và đóng góp chính từ các cột phân tích (nếu người dùng gán trường `Explain by`).
