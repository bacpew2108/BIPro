# Research: Phase O — Hoàn thiện Toàn diện Ứng dụng (`0.4 Beta`)

**Thư mục**: `specs/020-o-hoan-thien-04-beta` | **Ngày**: 2026-11-30 | **Spec**: [spec.md](spec.md)

Ghi lại 14 quyết định kỹ thuật (R1–R14) dựa trên rà soát trực tiếp codebase (tại `92b1f0d`) và nguồn REA Power BI Desktop `2.160.1151.0` đang lưu sẵn tại `build/l-out/rea/` và `build/visuals-rea/`.

---

## R1 — Tái sử dụng nguồn REA cục bộ & kiểm chứng 3 điểm `[SUY ĐOÁN]`

- **Tài nguyên sẵn có trên máy (0 cần bật VM trước khi code)**:
  - `build/l-out/rea/`: `Microsoft.PowerBI.Client.Windows.dll`, `Microsoft.PowerBI.ClientResources.dll`, `Microsoft.PowerBI.Client.Windows.Themes.dll`, `Microsoft.PowerBI.Tabular.dll`, `schemas/*.json`.
  - `build/visuals-rea/`: `desktop.min.js` (18 MB), `reportThemeSchema.json`, `desktop.export-pbip-dialog.min.js`, `Strings.vi.resjson`, `rea-js-evidence.json`.
- **3 lượt trích REA mục tiêu ở bước W0 mỗi nhóm**:
  1. **Nhóm 1 (`O1-05`):** Kiểm chứng cú pháp `Python.Execute` / `R.Execute` từ Mashup DLL/JS (`build/k-out/dot2-rea/dlls/` hoặc `build/l-out/rea/`).
  2. **Nhóm 2 (`O2-03`):** Kiểm chứng cấu trúc JSON `explorationState` khi Bookmark lưu slicer/filter trong `build/visuals-rea/desktop.min.js` và `bookmark_2.2.0`.
  3. **Nhóm 4 (`O4-01`):** Kiểm chứng schema `.pbip` trong `build/visuals-rea/desktop.export-pbip-dialog.min.js` và manifest `.pbit` (`DataModelSchema` UTF-16LE JSON) trong `Microsoft.PowerBI.Client.Windows.dll`.

---

## R2 — Mở khoá nhanh Nhóm 1 (`PageTabs`, `AddDataPanel`, 4 Visual Callbacks)

- **Phone tab (`Sources/BIPro/Report/ReportWorkspace.swift:217-226`)**: `MobileLayoutCanvas` và `state.isMobileLayout` đã hoàn thiện từ Phase L; chỉ cần thay nút `.disabled(true)` bằng thao tác chuyển `state.isMobileLayout = true/false`, di chuyển đường gạch chân `accentBrand`, chỉ vô hiệu khi `!state.canEditLayout`.
- **SQL Server tile (`Sources/BIPro/Report/AddDataPanel.swift:23-24, 45`)**: `SQLServerSource` (TDS 7.4) đã hoàn thiện ở Phase M; đặt `disabledReason: nil` và điều hướng `case .sqlServer: state.showGetData(kind: .sqlServer)`.
- **4 Callback visual (`ReportCanvas.swift:390-416`, `LiveVisual.swift`)**:
  - `VisualBox` nhận thêm `onSaveAnnotation: ((String, String?) -> Void)?` và `onChangeVisualType: ((String) -> Void)?` từ `ReportCanvas` (nối về `state.layout.setVisualAnnotation(...)` có Undo/Redo và `state.changeType(...)`).
  - `QnAVisualView.onConvertToVisual`: ngoài đổi `visualType`, tự động gán các `FieldRef` đã phân tích từ `QnAParsedIntent` (measure, cột nhóm, top N) vào đúng các well của visual đích.

---

## R3 — Bộ dữ liệu mẫu `Financials Sample` thuần Swift

- **Bằng chứng REA**: Power BI Desktop `2.160.1151.0` phân phối `SampleData\Financial Sample.xlsx` gồm đúng **16 cột**:
  `Segment`, `Country`, `Product`, `Discount Band`, `Units Sold`, `Manufacturing Price`, `Sale Price`, `Gross Sales`, `Discounts`, `Sales`, `COGS`, `Profit`, `Date`, `Month Number`, `Month Name`, `Year`.
- **Quyết định**: Không nhúng tệp `.xlsx` nhị phân vào bundle. Viết `SampleDatasetBuilder.swift` sinh bảng `Financials` tất định (~480 dòng: 5 quốc gia `Canada, France, Germany, Mexico, United States of America` × 6 sản phẩm `Amarilla, Carretera, Montana, Paseo, VTT, Velo` × 5 phân khúc × 16 tháng trong 2 năm) với công thức số học nhất quán (`Gross Sales = Units Sold * Sale Price`, `Sales = Gross Sales - Discounts`, `Profit = Sales - COGS`), kèm 3 measure sẵn dùng (`Total Sales`, `Total Profit`, `Profit Margin %`).

---

## R4 — `Python.Execute` & `R.Execute` trong `MEngine` và Power Query Editor

- **Kiến trúc an toàn**: Tái sử dụng mô hình cô lập của `ScriptVisualRunner`:
  - Xuất từng bảng trong record tham số đầu vào (mặc định `dataset`) thành tệp CSV RFC-4180 trong thư mục tạm riêng dưới `FileManager.default.temporaryDirectory`.
  - Tạo wrapper script Python (`pandas.read_csv` → chạy mã người dùng → tìm mọi `pandas.DataFrame` sinh ra và ghi CSV kết quả) hoặc R (`read.csv` → chạy mã người dùng → xuất mọi `data.frame` sinh ra thành CSV).
  - Bắt buộc qua cờ **opt-in tin cậy** theo phiên (`ScriptTrustStore`) trước khi gọi `Process` với timeout cứng `15s` và dọn sạch thư mục tạm trong `defer`.
  - Kết quả trả về đúng kiểu `MTable` gồm 2 cột `[Name, Value]` (mỗi `Value` là một `MTable`), khớp hoàn toàn biểu thức Power BI Desktop `{[Name="df"]}[Value]` `[SUY ĐOÁN — xác minh lại ở W0 Nhóm 1]`.

---

## R5 — Mở rộng `OptionsDialog` (4/22 → 13/22) & `AutoRecoveryManager`

- **Bằng chứng REA**: `Microsoft.PowerBI.Client.Windows.dll` liệt kê các nhóm cấu hình cục bộ `pythonconfig`, `rconfig`, `queryreduction`, `autorecovery`, `savesettings`, `security`, `reportsettings`.
- **Phân loại 22 mục trong `OptionsDialog`**:
  - **4 mục đang bật sẵn** (giữ nguyên).
  - **9 mục mở khoá mới**: `global.pythonScripting`, `global.rScripting`, `global.pqEditor`, `global.security`, `global.saveRecover`, `file.autoRecovery`, `file.queryReduction`, `file.regional`, `file.reportSettings`.
  - **9 mục giữ vô hiệu có tooltip lý do** (Cloud/DirectQuery/Windows Telemetry/Updates/Copilot/Published Model).
- **`AutoRecoveryManager`**:
  - Chu kỳ `1 / 5 / 10 phút` (tuỳ chọn trong `AppPreferences`), chỉ lưu khi tài liệu bẩn (`isDirty`), ghi atomic vào `~/Library/Application Support/BIPro/AutoRecovery/<docUUID>.bipro-recovery` (metadata JSON + snapshot `.pbix` tạm nếu đã sửa), tự xoá khi người dùng lưu hoặc đóng sạch.
  - Khi mở ứng dụng, nếu phát hiện tệp recovery còn sót, hiện thanh/hộp thoại cho phép **Khôi phục** hoặc **Bỏ qua & xoá**.

---

## R6 — TMDL Diff (LCS) & Tab Kịch bản TMDL rời

- **Thuật toán diff**: Cài Myers/LCS theo dòng thuần Swift (`TMDLDiffEngine`) với tối ưu bỏ qua tiền tố/hậu tố giống nhau và gom ngữ cảnh ±3 dòng; với tệp quá lớn (> 8.000 dòng) tự động chia khối theo ranh giới `table`/`model`/`role` để luôn chạy dưới 50ms.
- **Tab kịch bản rời (`New TMDL script`)**: Lưu mảng `TMDLScriptTab(id, title, text)` trên `TMDLWorkspaceState`; tab mặc định `Model` vẫn phản ánh toàn bộ mô hình, các tab `Script N` khởi tạo với mẫu `createOrReplace` và khi bấm `Áp dụng` chỉ hợp nhất các đối tượng khai báo trong tab đó vào `ModelEditor` (có Undo).

---

## R7 — Bookmark khôi phục Bộ lọc & Slicer (`suppressData == false`)

- **Hiện trạng**: `ReportInteraction.swift:296` mới đổi trang và ẩn/hiện visual; chưa chụp/khôi phục trạng thái slicer & filter.
- **Quyết định**:
  - Xác minh cấu trúc `explorationState` từ `desktop.min.js` ở W0 Nhóm 2 `[SUY ĐOÁN]`.
  - Mở rộng `BookmarkState` trong `PBIXKit/ReportBookmarks.swift` để giữ được cả:
    1. Cấu trúc `explorationState` chuẩn Power BI Desktop (tương thích mở trên Desktop 2.160).
    2. Bản chụp gọn `capturedSlicers` & `capturedFilters` đảm bảo round-trip 100% chính xác trên BI Pro.
  - Khi áp dụng bookmark có `suppressData == false`, đẩy snapshot hiện tại vào undo stack rồi khôi phục đồng bộ `slicers`, `userFilters` và `selection`.

---

## R8 — `Value.NativeQuery` có tham số & Đổi tên Bảng tính toán

- **`Value.NativeQuery` (`SourceFunctions.swift`)**:
  - Hỗ trợ `parameters` dạng `MList` (vị trí) và `MRecord` (theo tên).
  - Bộ tách token SQL an toàn bỏ qua chuỗi đơn `'...'`, định danh `"..."`/`[...]` và comment `--` / `/* */`.
  - Ánh xạ placeholder chuẩn theo từng connector: PostgreSQL (`$1`, `$2` hoặc `@name` → `$n`), SQLite & MySQL (`?` hoặc `@name` → `?`), SQL Server (`@p1`, `@name`), escape đúng kiểu (số, chuỗi doubling `'`, ngày ISO-8601, boolean, `NULL`).
- **Đổi tên bảng tính toán (`CalculatedEditor.swift`)**:
  - Khi phân tích biểu thức `LeftName = <DAX>` mà `LeftName != currentTable.name`: kiểm tra hợp lệ (không rỗng, không trùng tên bảng khác) rồi gọi quy trình Cascade Rename sẵn có của `ModelEditor` trước khi cập nhật biểu thức DAX (gom chung 1 bước Undo).

---

## R9 — Vẽ thực tế 31 thuộc tính Format Pane (`rendered: false` → `true`)

- **Phân bổ rõ theo lớp hiển thị (tôn trọng Constitution V — renderer chỉ đọc `VisualFormat`, không biết DAX)**:
  1. `VisualFrame` (`ReportCanvas.swift`): `title.fontFamily`, `title.titleWrap`, `subTitle.*`, `divider.*`, `dropShadow.*` (tính `offsetX = cos(angleRad) * distance`, `offsetY = sin(angleRad) * distance`, `radius = blur`, kết hợp opacity theo `1 - transparency/100`), `padding.*`, `visualHeader.show`.
  2. `CartesianChart.swift`: `valueAxis.show`/`showAxisTitle`/`invertAxis`, `categoryAxis.show`/`showAxisTitle`, `zoom.show` (cài `AxisZoomRangeSlider` SwiftUI thuần kéo 2 đầu lọc miền hiển thị trục), `lineStyles.areaShow` & `fillTransparency` (vẽ `AreaMark` bán trong suốt bên dưới `LineMark`).
  3. `MatrixVisual.swift`: `grid.gridHorizontal`/`gridVertical`, `rowHeaders.unfrozen` (đặt cột tiêu đề hàng vào chung `ScrollView(.horizontal)` thay vì ghim cố định), `general.layout` hỗ trợ đủ 3 chế độ `Compact` (1 cột thụt lề), `Outline` (tách cột kèm tổng phụ đầu/cuối nhóm), `Tabular` (mỗi cấp 1 cột phẳng ngang hàng).
  4. `FormatCatalog.swift`: bật `addable: true` cho `text`, `fill`, `outline` của `actionButton` và đổi `rendered: true` cho đủ 31 thuộc tính.

---

## R10 — Chiều sâu 3 Visual mới (`ReportPageTooltip`, `AzureMapVisual`, `CardVisual` v2)

- **Live DAX Report Page Tooltip**:
  - Khi di chuột vào `DataPointID` trên visual có `ReportPageTooltipConfig`:
    1. Hiện ngay khung tooltip với dữ liệu tóm tắt tức thì (0ms trễ).
    2. Đặt lịch tác vụ debounce `120ms`; nếu điểm vẫn đang trỏ và chưa có trong LRU cache (`capacity = 32`), chạy song song tối đa 4 visual của trang Tooltip với bộ lọc bổ sung là ngữ cảnh điểm dữ liệu đang trỏ.
    3. Huỷ ngay `Task` trước nếu con trỏ rời đi hoặc sang điểm khác.
- **Azure Map + Apple MapKit**:
  - Thêm chế độ nền `AzureMapBaseStyle` (`.offlineVector` mặc định | `.appleMapKit`).
  - Khi chọn `.appleMapKit`, dùng `MapKit.Map` native SwiftUI hiển thị bản đồ thực tế và đặt `MapAnnotation` / `MapCircle` / `MapPolyline` theo đúng toạ độ `(lat, lon)` cho 4 tầng dữ liệu.
- **Card Visual v2**:
  - Bổ sung đọc `referenceLabel` (nhãn phụ + giá trị so sánh `%` hoặc delta) và `miniSparkline` (tái sử dụng renderer mini-line của Phase L) hiển thị gọn dưới KPI chính trong từng ô thẻ.

---

## R11 — Nâng cấp `.pbix` Legacy (`Report/Layout`) sang PBIR

- **Vấn đề**: Các tệp `.pbix` tạo bằng Power BI Desktop cũ lưu báo cáo trong một tệp JSON UTF-16LE duy nhất `Report/Layout` (trong đó mỗi `visualContainer.config` là chuỗi JSON lồng nhau).
- **Quyết định**: Tạo `LegacyToPBIRConverter.swift` trong `Sources/PBIXKit/Writing/`:
  - Đọc cấu trúc `Report/Layout` qua parser sẵn có của `PBIXKit`.
  - Phát sinh trọn bộ `Report/definition/version.json`, `report.json`, `pages/pages.json`, `pages/<id>/page.json`, `pages/<id>/visuals/<vid>/visual.json` chuẩn PBIR `2.1.0` / `2.15.0`.
  - **Không chạm tới `DataModel` ABF**, `DataMashup`, `SecurityBindings` hay `StaticResources`.
  - Trên UI, khi mở tệp legacy hiển thị banner *"Tệp đang ở định dạng báo cáo cũ — Nâng cấp sang PBIR để chỉnh sửa đầy đủ"* kèm nút bấm; sau khi nâng cấp đánh dấu `isDirty` để người dùng lưu thành bản mới.

---

## R12 — Định dạng `.pbip` (Project Folder) & `.pbit` (Template)

- **`.pbip` (`Sources/PBIXKit/PBIP/`)**:
  - Thư mục dự án gồm `<Name>.pbip` (JSON trỏ đường dẫn tương đối tới `<Name>.Report`), `<Name>.Report/definition/**` (đọc/ghi bằng bộ PBIR sẵn có), và `<Name>.SemanticModel/definition/*.tmdl` (đọc/ghi bằng bộ TMDL sẵn có).
  - Xác minh chính xác trường JSON trong `.pbip` và `.platform` bằng REA từ `desktop.export-pbip-dialog.min.js` ở W0 Nhóm 4 `[SUY ĐOÁN]`.
- **`.pbit` (`Sources/PBIXKit/PBIT/`)**:
  - `.pbit` là gói ZIP cấu trúc giống `.pbix` nhưng thay `DataModel` nhị phân bằng `DataModelSchema` (JSON UTF-16LE mô tả bảng, cột, measure, quan hệ, tham số và truy vấn M) và không chứa dữ liệu dòng.
  - Khi mở `.pbit`: đọc `DataModelSchema` + `Report`, nếu mô hình có Power Query Parameters thì mở hộp thoại nhập giá trị tham số trước, sau đó chạy Refresh để nạp dữ liệu cục bộ.
  - Mở khoá nút Import/Export `.pbit` trên `BackstageView.swift`.

---

## R13 — `OData.Feed`, `List.Generate` & Xuất Excel `.xlsx`

- **`ODataSource` (`Sources/Connectors/OData/ODataSource.swift`)**:
  - Dùng `URLSession` (tuỳ chọn xác thực Anonymous / Basic / Bearer / API Key qua `CredentialVault`).
  - Đọc `$metadata` bằng `Foundation.XMLParser` để liệt kê danh sách `EntitySet` và kiểu cột trong Navigator.
  - Đọc dữ liệu JSON OData v4 (`value`, `@odata.nextLink`) và OData v3 (`d.results`, `d.__next`), tự động theo `nextLink` với giới hạn bảo vệ chống vòng lặp (mặc định tối đa 500 trang hoặc phát hiện URL lặp).
- **`List.Generate` (`Sources/MEngine/Functions/ListGenerate.swift`)**:
  - Hỗ trợ đủ 3 tham số (`initial, condition, next`) và 4 tham số (`initial, condition, next, selector`) đúng chuẩn Power Query M, đặt trần an toàn 100.000 phần tử (cấu hình được trong test) để chống treo khi điều kiện dừng sai.
- **`XLSXExporter` (`Sources/BIPro/Export/XLSXExporter.swift`)**:
  - Sinh tệp `.xlsx` chuẩn OOXML Minimal: `[Content_Types].xml`, `_rels/.rels`, `xl/workbook.xml`, `xl/_rels/workbook.xml.rels`, `xl/styles.xml`, `xl/sharedStrings.xml`, `xl/worksheets/sheet1.xml`.
  - Hỗ trợ đúng kiểu ô: số (`t="n"`), chuỗi dùng Shared Strings đã XML-escape (`t="s"`), boolean (`t="b"`), ngày (Excel serial date + `numFmtId="14"`), tiêu đề in đậm. Nén bằng `ZipWriter` có sẵn của `PBIXKit`.

---

## R14 — Phiên bản phát hành `0.4 Beta` (Không đóng gói `.dmg`)

- Người dùng đã chốt giữ phiên bản đích **`0.4 Beta`** (`CFBundleShortVersionString = "0.4.0"`, hiển thị `"0.4 Beta"`) cho `BI Pro.app` và 2 Quick Look extensions (`PBIXQuickLook.appex`, `PBIXThumbnail.appex`), đóng gói bằng `zsh scripts/build-app.sh release` và kiểm `codesign --verify --deep --strict`.
- Không tạo `scripts/build-dmg.sh` hay tệp `.dmg`.
