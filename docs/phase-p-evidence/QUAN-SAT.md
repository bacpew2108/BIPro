# Quan sát Power BI Desktop — hoàn thiện Phase P (2026-12-07)

Desktop `2.160.1151.0` trên VM Windows 11, chưa đăng nhập. Người dùng cho phép điều khiển VM cho buổi này. Ảnh ở `vm/`, tệp mẫu do Desktop lưu ở `vm/` và `pbiviz/`.

## 0. Kết quả kiểm Phase P trước buổi quan sát

| Tính năng | Trạng thái trong code |
|---|---|
| Xuất `.pptx` | Hỏng (PowerPoint đòi Repair). **Đã sửa 2026-12-07** (`notesMaster`, `fmtScheme` đủ 3 mục); PowerPoint Mac mở sạch (`pptx-powerpoint-mac.png`). |
| `.pbip` lưu thẳng + theo dõi | `attachPBIPProject` chỉ gọi trong test; mở `.pbip` không gắn dự án, ⌘S không ghi về thư mục, banner không bao giờ hiện; `importPBIPProject` bỏ mất TMDL. |
| `.pbiviz` | Không có nút nhập (`AXID.visImportPbiviz` chưa gắn), `CustomVisualHostView` không được dùng, không lưu vào `.pbix`; bridge không chạy được JS visual thật (xem §1.4). |
| Hỏi tham số `.pbit` | Có nối giao diện; đọc sai mẫu thật (xem §3). |

## 1. Custom visual `.pbiviz`

**Tệp mẫu:** `pbiviz/biproProbe.pbiviz`, đóng gói bằng công cụ chính thức `powerbi-visuals-tools 7.2.2` (`pbiviz new` mẫu default + `pbiviz package`; chạy tạm trong scratchpad, không thêm vào dự án). `guid = biproProbe39C6EF64846D483990E134FAF1AE1D60`, API `5.11.0`.

### 1.1 Cấu trúc tệp `.pbiviz`
ZIP gồm `package.json` (tab, có `resources[{resourceId:"rId0", sourceType:5, file:"resources/<guid>.pbiviz.json"}]`, `visual`, `author`, `metadata.pbivizjson.resourceId`) và `resources/<guid>.pbiviz.json` với `visual`, `author`, `apiVersion`, `style`, `stringResources`, `capabilities` (`dataRoles`, `objects`, `dataViewMappings`, `privileges`), `content{js, css, iconBase64}`, `visualEntryPoint`, `externalJS`, `assets`. Khớp cái `PBIVizReader` đang đọc.

### 1.2 Nhập vào Desktop
- Ribbon Home ▸ **More visuals ▾** ▸ **From AppSource** | **From my files** (tooltip "Import a Power BI visual from your files.").
- From my files mở hộp cảnh báo **"Caution: Import custom visual"**: "Custom visuals aren't provided by Microsoft and could contain security or privacy risks. Only import a custom visual if you trust its author and source.", liên kết "Learn more about custom visuals", ô "Don't show this dialog again", nút **Import** / **Cancel** (`vm/01-…png`).
- Import ▸ hộp Open lọc "Power BI visual files (*.pbiviz)" ▸ hộp **"Import successful" — "The visual was successfully imported into this report."** + OK (`vm/02-…png`).
- Biểu tượng visual mới hiện ở **hàng riêng dưới thư viện visual** của pane Visualizations, tooltip là `displayName`.
- Bấm biểu tượng thêm visual 300×300 vào trang; pane Build hiện các ô theo `dataRoles.displayName` ("Category Data", "Measure Data"). Tích trường ở pane Data điền vào ô đầu phù hợp. Visual mẫu vẽ "Update count: 5"; tiêu đề tự đặt "Sum of Sales by Country" (`vm/03-…png`).

### 1.3 Cách Desktop lưu trong `.pbix` (`vm/cv_file.pbix`)
- Gói nhúng ở `Report/CustomVisuals/<guid>/package.json` (Desktop ghi lại JSON dạng gọn, cùng nội dung, thứ tự khoá khác) và `Report/CustomVisuals/<guid>/resources/<guid>.pbiviz.json` (**giống hệt từng byte** tệp gốc).
- `report.json` thêm vào `resourcePackages`:
  ```json
  {"name":"<guid>","type":"CustomVisual","items":[{"name":"<guid>.pbiviz.json","path":"<guid>.pbiviz.json","type":"CustomVisualMetadata"}]}
  ```
  Schema PBIR còn cho các kiểu mục `CustomVisualJavascript`, `CustomVisualsCss`, `CustomVisualIcon`… nhưng Desktop 2.160 chỉ ghi `CustomVisualMetadata`. Visual từ AppSource ghi vào `publicCustomVisuals` (chưa quan sát được vì không đăng nhập).
- `visual.json`: `visualType = <guid>`; `query.queryState` khoá theo `dataRoles.name` (`category`, `measure`), có `sortDefinition` mặc định (giảm dần theo measure, `isDefaultSort`), `filterConfig` tự sinh một bộ lọc cho mỗi trường.
- `[Content_Types].xml` không đổi (Default `json`).

### 1.4 Cách JS visual đăng ký với host
JS (webpack) đọc `window.powerbi` **lúc nạp** và gán `powerbi.visuals.plugins[<guid>] = {name, displayName, class, apiVersion, create: (options) => new Visual(options), createModalDialog, custom: true}`. Host phải tạo `window.powerbi` trước khi chạy JS, gọi `create({element, host})` rồi `visual.update({dataViews, viewport, type})` với `DataView` chuẩn Power BI (`categorical` theo `dataViewMappings`). Bridge BI Pro hiện chỉ gọi `window.renderBIProVisual` → visual thật không vẽ.

## 2. Dự án `.pbip` (`vm/pbip-desktop/`)

### 2.1 Lưu
File ▸ Save as ▸ Browse this device ▸ "Save as type" có **Power BI file (*.pbix)**, **Power BI template files (*.pbit)**, **Power BI project files (*.pbip)** (sẵn, không cần bật preview). Sau khi lưu, tiêu đề cửa sổ: "cvproj • Last saved: … **(Power BI Project)**"; ⌘S sau đó ghi về thư mục dự án.

### 2.2 Cấu trúc Desktop ghi (khác `PBIPWriter` của BI Pro)
| Mục | Desktop | BI Pro hiện tại |
|---|---|---|
| `.gitignore` gốc | `**/.pbi/localSettings.json`, `**/.pbi/cache.abf` | không có |
| `$schema` trong `.pbip`, `definition.pbir`, `definition.pbism` | **không ghi** | có ghi |
| `definition.pbism` `version` | `4.2` | `4.0` |
| `<X>.Report/.platform`, `<X>.SemanticModel/.platform` | có (`gitIntegration/platformProperties/2.0.0`, `metadata.type/displayName`, `config.version "2.0"`, `logicalId` GUID) | không có |
| `<X>.Report/.pbi/localSettings.json` | `version 1.0`, `securityBindingsSignature` (DPAPI, gắn máy) | không có |
| `<X>.SemanticModel/.pbi/` | `cache.abf` (dữ liệu, ~72 KB), `editorSettings.json`, `localSettings.json` | không có |
| `<X>.SemanticModel/diagramLayout.json` | có | không có |
| TMDL | `database.tmdl` (`compatibilityLevel: 1606`), `model.tmdl` (`ref table`, `ref cultureInfo`, annotation `PBI_ProTooling = ["DevMode"]`), `relationships.tmdl`, `cultures/en-US.tmdl`, `tables/*.tmdl` | theo `workspace.tmdlDocuments` |
| Custom visual | `<X>.Report/CustomVisuals/<guid>/…` y như trong `.pbix` | (chưa lưu) |

Phase O đã xác nhận Desktop mở được `.pbip` do BI Pro ghi (thiếu các mục trên vẫn mở).

### 2.3 Thay đổi từ bên ngoài
Sửa `page.json` (đổi `displayName`) bằng tiến trình khác khi Desktop đang mở dự án: trong ~10 s Desktop hiện **banner cảnh báo** đầu canvas "This project's files were changed externally. Apply to view the latest changes." với nút **"Apply external changes"** và nút đóng ✕ (`vm/04-…png`). Chưa bấm được nút trong buổi này: `[SUY ĐOÁN]` Apply tải lại báo cáo từ thư mục.

## 3. Mẫu `.pbit` có tham số (`vm/dot4-desktop.pbit`, từ `build/k-out/dot4/desktop/dot4.pbix`)

### 3.1 Lưu
Save as ▸ kiểu `.pbit` ▸ hộp **"Export a template"** có ô "Template description", OK/Cancel (`vm/05-…png`).

### 3.2 Nội dung
- Phần: `Version` (UTF-16LE `1.32`, không BOM), `DataModelSchema` (UTF-16LE không BOM, có CRLF thụt lề), `DiagramLayout`, `Metadata`, `Settings`, `SecurityBindings`, **`UnappliedChanges`** (`application/json`), `Report/definition/**`, `Report/StaticResources/**`. Không có `DataModel`.
- `model.expressions` giữ tham số với **giá trị hiện tại bị thay bằng `null`**: `null meta [IsParameterQuery=true, List={50, 100, 200}, DefaultValue=100, Type="Number", IsParameterQueryRequired=true]`, `null meta [IsParameterQuery=true, Type="Text", IsParameterQueryRequired=true]`; kèm `description`, `lineageTag`, annotation `PBI_ResultType`.
- Bảng giữ `partitions[].source` M (dạng mảng dòng); bảng tham chiếu tham số qua M.
- `PBITReader` của BI Pro lấy phần trước ` meta ` làm mặc định → sẽ điền chữ `null`; không đọc `DefaultValue`, `List`, `Type`, `IsParameterQueryRequired`.

### 3.3 Mở mẫu
Mở `.pbit` ▸ Desktop mở báo cáo trống phía sau và hộp hỏi tham số (`vm/06-…png`): tiêu đề = tên mẫu ("dot4"); mỗi tham số một dòng, nhãn = tên + biểu tượng ⓘ (mô tả); tham số có `List` là **danh sách chọn**, điền sẵn `DefaultValue` (100); không có mặc định thì ô trống; nút **Load** (nút tách, có mũi tên phụ) và **Cancel**. `[SUY ĐOÁN]` Load chạy các truy vấn M với giá trị đã nhập rồi nạp dữ liệu; mũi tên phụ có lẽ là "Edit" (mở Power Query).

### 3.4 Golden Load 200/North (T002, 2026-12-08)

- Mở `dot4-desktop.pbit` trong Desktop 2.160; hộp tham số: pMinAmount là ô chọn 50/100/200 (mặc định 100), pRegion trống, mỗi tham số có (i) mô tả.
- Chọn 200, nhập North (dán qua clipboard; gõ phím từ Mac bị bộ gõ Telex đổi chữ), Load: T_ParamFiltered 1 dòng, T_EnteredData 2, T_ParamScaled 2 ([ảnh](vm/07-dot4-load-200-north.png)).
- Lấy dữ liệu bằng `EVALUATE '<bảng>'` qua `daxq.ps1`, ghi `vm/dot4-golden/<bảng>.tsv`. BI Pro khớp (T049).

## 3b. Cổng đợt 022 trên Desktop 2.160 (T059, 2026-12-08)

Kết quả từng tệp ở [gate/KET-QUA.md](gate/KET-QUA.md). Hai điều mới thấy:

- `.pbip` không gắn với Desktop trong Windows (`assoc .pbip` không có): mở bằng `PBIDesktop.exe "<đường dẫn>"`.
- Lần cổng đầu, Desktop mở dự án báo "One or more calculated objects need to be manually refreshed" và "Some of the tables have incomplete or no data", `COUNTROWS('Financials')` BLANK. Nguyên nhân là cách chép, không phải Desktop: `xcopy` không `/H` bỏ qua thư mục ẩn `.pbi/`, nên Desktop không thấy `cache.abf`. Chép bằng `xcopy /E /I /Y /H` thì dự án gốc mở có đủ 480 dòng, không dải cảnh báo; bỏ cả `localSettings.json` Desktop vẫn dùng cache (giả thuyết `localSettings` trước đó sai).
- **Quy tắc dùng cache (T065, quan sát 2026-12-08):** Desktop áp TMDL lên `cache.abf`. Bảng nào trong cache lệch định nghĩa TMDL thì Desktop bỏ dữ liệu bảng đó và hiện hai dải trên. Hai chỗ lệch đã gặp với cache BI Pro ghi:
  - Truy vấn phân vùng khác từng ký tự: Desktop đọc khối biểu thức nhiều dòng bằng cách chỉ bỏ đúng phần thụt lề của khối (tab) và giữ nguyên dấu cách bên trong (`    Source = …`). Bộ đọc TMDL của BI Pro trước đây đổi 4 dấu cách thành tab.
  - Tên bảng ngày tự động (`LocalDateTable_<guid>`, `DateTableTemplate_<guid>`) và tên quan hệ của chúng khác TMDL: BI Pro dựng lại mô hình đã sinh guid mới.
  - Sửa cả hai (BI Pro giữ đúng văn bản và tên của TMDL): Desktop mở `pbip-nocache` dùng thẳng cache BI Pro ghi, không dải cảnh báo ([ảnh](gate/pbip-nocache-desktop.png)); `pbip` (cache BI Pro ghi lại sau khi lưu) có đủ 480 dòng ([ảnh](gate/pbip-desktop-reopen.png)).
- **Bảng 0 dòng (T066):** Desktop lưu bảng 0 dòng (`T_Empty` trong `cv-empty.pbix`) như sau. Mỗi cột chỉ có `.idf` (152 B; RowNumber 144 B) và `.idfmeta` (264 B), giống nhau cho mọi kiểu. Không có tệp từ điển và không có bảng `H$`. `DictionaryStorage` vẫn Type 1, `StorageFileID 0`, `Size` theo kiểu (chuỗi 16904, số nguyên và logic 1296, số thực và ngày 2280). `AttributeHierarchyStorage` có MaterializationType 2, -1/-1, `DistinctDataCount 0`. `SegmentMapStorage` là `3,0,1,0`. Tệp golden ở `vm/empty-table/`. BI Pro ghi khớp từng byte; Desktop mở `pbip-nocache` có Financials 0 dòng (truy vấn rỗng gốc) không báo lỗi.

- **Ba điểm `[SUY ĐOÁN]` (T067, 2026-12-08):**
  - Tiêu đề cửa sổ dự án: Desktop đặt `MainWindowTitle` = `cvproj`, chỉ tên dự án, không hậu tố. BI Pro đổi theo (trước đó là `cvproj (dự án Power BI)`).
  - Gói không còn visual nào dùng: mở dự án đã bỏ thư mục visual biproProbe rồi Ctrl+S. Desktop ghi lại `.pbip`, `CustomVisuals/<guid>/` và mô hình (giờ sửa 19:50:10), nhưng giữ gói và mục `resourcePackages` trong `report.json` (các tệp `definition/` không đổi nên không ghi lại). Vậy Desktop không gỡ gói theo việc còn visual dùng hay không, khớp BI Pro. Chưa thử xoá visual bằng chuột trong phiên.
  - Nhập lại cùng guid (dự án đã có biproProbe): More visuals ▸ From my files ▸ Import ▸ chọn cùng `.pbiviz`. Desktop hỏi "Visual already exists — The report already contains a copy of this visual version 1.0.0.0. Do you want to update this visual to version 1.0.0.0?" (Update/Cancel; [ảnh](gate/pbiviz-reimport-desktop.png)). Update thì báo "Import successful". Lưu xong vẫn một thư mục `CustomVisuals/<guid>/`, `report.json` không đổi: không nhân đôi. BI Pro trước đây thay gói ngay, không hỏi; nay hỏi như Desktop (`bipro.cv.reimport`).
  - Lúc mở dự án, Desktop có thể tự bật hộp đăng nhập "Enter your email address": bấm Cancel, không nhập gì.

- **Sửa sau `/code-review` lần 2 (2026-12-08), chưa quan sát trên Desktop, `[SUY ĐOÁN]`:**
  - ⌘S khi thư mục dự án đã đổi bên ngoài (banner đang hiện hoặc đổi mà chưa báo): BI Pro không ghi đè lặng lẽ, hỏi Ghi đè / Áp dụng thay đổi bên ngoài / Huỷ (`bipro.pbip.saveConflict`). Đã quan sát (§5): Desktop ghi đè lặng lẽ; BI Pro cố ý giữ hộp hỏi.
  - Mở dự án có TMDL BI Pro chưa áp dụng được (bảng mới không có dữ liệu, xoá bảng/cột, đổi quan hệ): BI Pro liệt kê trong một hộp (`bipro.pbip.openWarnings`) và khi lưu giữ nguyên chữ của các tệp đó. Không báo phần mà TMDL của BI Pro không mang (`annotation`, `lineageTag`, model/vai trò/ngôn ngữ), vì nó luôn khác TMDL của Desktop dù không ai sửa. Desktop áp TMDL lên cache (§3b) nên không có hộp tương ứng.
  - Backstage ▸ Lưu bản sao ▸ `.pbip`: ghi bản sao có thay đổi đang sửa; tài liệu vẫn gắn dự án cũ và còn thay đổi chưa lưu. Khác với Lưu thành `.pbip`, vốn chuyển tài liệu sang dự án mới.

## 5. Đợt 023: TMDL khi lưu, mô hình dùng chung (T001, 2026-12-08)

Desktop `2.160.1151.0` trên VM. Agent lái VM, không cần bấm chuột: mở bằng `openpbi.ps1`, sửa mô hình qua TOM, lưu bằng Ctrl+S (`ck.sh 39`). Dự án thử chép từ `pbip-desktop`. Tệp và ảnh ở `vm/pbip-023/`.

- **Mô hình ngoài thư mục dự án:**
  - Dời `cvproj.SemanticModel` sang `../Shared/`, `definition.pbir` đặt `byPath` = `../../Shared/cvproj.SemanticModel`.
  - Desktop mở bình thường: tiêu đề "cvproj • Last saved… (Power BI Project)", Financials 480 dòng lấy từ `cache.abf` của mô hình ngoài (`01-…png`).
  - Ctrl+S ghi mô hình về đúng thư mục ngoài, giữ nguyên `byPath`, không tạo mô hình trong dự án.
- **Thay đổi ngoài trên mô hình dùng chung:** sửa `Shared/…/tables/Financials.tmdl` bằng tiến trình khác. Trong ~15 s Desktop hiện cùng banner "This project's files were changed externally…" như với tệp trong dự án (`02-…png`).
- **Ctrl+S khi banner đang hiện:** Desktop **không hỏi**. Nó ghi đè thay đổi ngoài bằng mô hình đang mở (`formatString` của `Total Sales` sửa bên ngoài thành `$#,0.00` quay về `$#,0`), và banner biến mất. BI Pro (đợt 022) hỏi Ghi đè / Áp dụng / Huỷ. Người dùng chốt giữ hộp hỏi, cố ý khác Desktop (spec 023 Clarifications).
- **Desktop lưu TMDL tối thiểu:**
  - Đổi `formatString` của `Total Profit` qua TOM rồi lưu: Desktop ghi lại mọi tệp (giờ sửa mới), nhưng nội dung chỉ đổi **một dòng** (`Financials.tmdl` dòng 9). Mọi tệp TMDL khác trùng từng byte, vẫn CRLF (`Financials.sau-doi-formatString.tmdl`).
  - Đây là mức BI Pro cần đạt (SC-001).
- **Measure mới:**
  - Thêm `Test M` qua TOM (không đặt `LineageTag`) rồi lưu: khối mới `measure 'Test M' = …` nằm ngay sau measure cuối cùng, trước cột đầu tiên, cách một dòng trống, CRLF (`Financials.sau-them-measure.tmdl`).
  - Desktop **không tự cấp** `lineageTag` khi lưu đối tượng thiếu nó, và mở lại tệp đó không lỗi, measure tính đúng (`03-…png`).
  - Measure tạo bằng giao diện Desktop luôn có `lineageTag` (golden `pbip-desktop`). BI Pro cấp `LineageTag` khi ghi metadata, như giao diện Desktop.
- Dọn VM: `taskkill`, `rmdir /S /Q C:\Users\bacpew\p23`, kiểm `if exist` → đã xoá.
- **Cổng SC-003 (T024, 2026-12-09):** Desktop mở dự án BI Pro đã sửa (thêm measure, đổi `formatString`) không lỗi, cùng số, còn bảng ngày tự động và `variation`; Desktop lưu lại thì mọi tệp TMDL trùng từng byte bản BI Pro. Tức là bản BI Pro ghi ra đúng như Desktop sẽ ghi. Chi tiết: `gate/KET-QUA.md`.

## 6. Đợt 024: truy vấn, tham số, chú thích mô hình trong TMDL (T001, 2026-12-09)

Desktop `2.160.1151.0` trên VM. Agent lái VM bằng chuột Mac (được phép, spec 024), làm trong Power Query Editor như người dùng.
- Dự án thử chép từ `pbip-desktop`. 11 thao tác làm **nối tiếp** trên cùng một dự án; sau mỗi thao tác lưu (Ctrl+S) và chép cả dự án về `vm/pbip-params-steps/NN-<thao-tác>/` (bỏ `.pbi/localSettings.json`: chữ ký DPAPI của máy VM).
- Mỗi cặp liền nhau (trước, sau) là một mẫu golden. Bước `03-query-add` là dự án `pbip-params` của research R1.

| Bước | Thao tác Desktop | Tệp TMDL đổi |
|---|---|---|
| `01-first-param` | Thêm tham số `Threshold` (Decimal Number, bắt buộc, 10, mô tả "Sales threshold") | tạo `expressions.tmdl`; `PBI_QueryOrder` thêm tên |
| `02-param-add` | Thêm `Region` (Text, bắt buộc, danh sách North/South, mặc định North, hiện tại North) | khối mới nối cuối tệp; `PBI_QueryOrder` thêm tên |
| `03-query-add` | Blank Query `Countries` (M `let … in` nhiều dòng), tắt Enable load, nhóm mới `Helpers` | khối mới nối cuối; `model.tmdl` thêm `queryGroup Helpers`; `PBI_QueryOrder` thêm tên |
| `04-param-value` | `Threshold` 10 → 20 | một dòng (giá trị) |
| `05-param-list-value` | `Region` North → South | một dòng (giá trị; `List`, `DefaultValue` giữ nguyên) |
| `06-query-edit` | Thêm bước `Sorted` vào `Countries` | chỉ các dòng M |
| `07-group-move` | Chuyển `Threshold` vào `Helpers` | thêm dòng `queryGroup: Helpers` sau `lineageTag`; `PBI_QueryOrder` **không** đổi |
| `08-query-reorder` | Move Up `Countries` lên trên `Threshold` | chỉ `PBI_QueryOrder`; thứ tự khối trong `expressions.tmdl` **không** đổi |
| `09-query-rename` | Đổi tên `Countries` → `CountryList` | dòng đầu khối và tên trong `PBI_QueryOrder`; `lineageTag` giữ nguyên |
| `10-query-delete` | Xoá `CountryList` | bỏ cả khối (gồm dòng trống cuối khối); bỏ tên trong `PBI_QueryOrder`; `queryGroup Helpers` còn |
| `11-all-delete` | Xoá `Threshold`, `Region` | **xoá tệp** `expressions.tmdl`; `PBI_QueryOrder = ["Financials"]`; `queryGroup Helpers` rỗng vẫn còn |

**Cú pháp `expressions.tmdl`** (CRLF, thụt tab; nguyên văn ở `03-query-add`):

```
/// Sales threshold
expression Threshold = 10 meta [IsParameterQuery=true, Type="Number", IsParameterQueryRequired=true]
	lineageTag: 24d2f291-…

	annotation PBI_NavigationStepName = Navigation

	annotation PBI_ResultType = Number

/// Sales region
expression Region = "North" meta [IsParameterQuery=true, List={"North", "South"}, DefaultValue="North", Type="Text", IsParameterQueryRequired=true]
	…
expression Countries =
		let
		    Source = Financials,
		    …
		in
		    Countries
	lineageTag: 093c5140-…
	queryGroup: Helpers

	annotation PBI_NavigationStepName = Navigation

	annotation PBI_ResultType = Table

```

- Mô tả là các dòng `///` ngay trên `expression`. M một dòng ghi sau `= `; M nhiều dòng ghi `expression <tên> =`, rồi mỗi dòng M thêm hai tab (thụt lề của M giữ nguyên sau hai tab).
- Mục con: `lineageTag`, `queryGroup` (nếu có), dòng trống, rồi mỗi annotation cách nhau một dòng trống. Khối kết thúc bằng một dòng trống. Tệp không có dòng trống thừa giữa các khối.
- Thứ tự khối là thứ tự tạo (khối mới nối cuối tệp), không theo `PBI_QueryOrder`.
- `PBI_ResultType`: `Number` (Decimal Number), `Text`, `Table` (truy vấn bảng).
- `meta` của tham số theo thứ tự `IsParameterQuery`, `List`, `DefaultValue`, `Type`, `IsParameterQueryRequired`.

**`model.tmdl`:**
- Khối `queryGroup Helpers`, dòng trống, `	annotation PBI_QueryGroupOrder = 0`, dòng trống. Đặt sau thuộc tính `model` (sau khối `dataAccessOptions`), trước các `annotation` của mô hình.
- `PBI_QueryOrder` là JSON không khoảng trắng: thêm truy vấn thì nối tên cuối; đổi tên thì sửa tại chỗ; xoá thì bỏ tên; Move Up/Down thì sắp lại.
- Không thấy chú thích mô hình nào khác đổi theo các thao tác này.

**Khác:**
- Đổi giá trị tham số rồi Close & Apply: không có dải "cần làm mới" hay "pending changes"; Financials (không dùng tham số) vẫn có dữ liệu.
- Lưu khi PQ Editor còn thay đổi chưa áp dụng: Desktop hỏi "There are pending changes in your queries that haven't been applied" (Apply / Apply later / Cancel). Chọn Apply thì áp dụng rồi lưu.
- `cache.abf` đổi sau mỗi lần lưu.
- Ngoại lệ R8 (Desktop tự đổi chỗ khác ngoài thao tác): không thấy. Mọi bước chỉ đổi đúng các dòng nêu trên, nên SC-002 so được không cần ngoại lệ.
- VM bật bộ gõ tiếng Việt (Unikey, Telex): gõ phím bị đổi chữ (`North` → `Nỏth`). Agent chuyển sang E trong buổi và bật lại V sau buổi.
- Dọn VM: `taskkill`, `rmdir /S /Q C:\Users\bacpew\p24`, kiểm `if exist` → đã xoá; xoá `C:\Users\Public\pc.txt`. Ảnh chụp chỉ dùng để điều khiển (đã che email), xoá sau buổi.
- **Cổng SC-004 (T029, 2026-12-09):** Desktop mở dự án BI Pro đã sửa tham số và truy vấn (đổi `Threshold`, thêm `Limit`, sửa `Countries`) không lỗi. Manage Parameters và Power Query Editor thấy đúng giá trị, thư mục, thứ tự; Desktop lưu lại thì mọi tệp trùng từng byte bản BI Pro. Không thấy gì mới so với các điểm trên. Chi tiết: `gate/KET-QUA.md`.
- **Nhóm tính toán (2026-12-09, `vm/pbip-calcgroup/definition`):** Model view ▸ Calculation group trên `03-query-add`, Desktop hỏi bỏ implicit measures (Yes), lưu. Desktop **không** thêm bảng vào `PBI_QueryOrder`; `model.tmdl` thêm `\tdiscourageImplicitMeasures` (thuộc tính mô hình), `PBI_ProTooling = ["DevMode","CalcGroup"]` và `ref table 'Calculation group'`. Tệp bảng có khối `calculationGroup` với `calculationItem 'Calculation item' = SELECTEDMEASURE()`, cột `'Calculation group column'` (`sourceColumn: Name`, `sortByColumn: Ordinal`), cột `Ordinal` (int64, `formatString: 0`) và `partition 'Calculation group' = calculationGroup` (`mode: import`). BI Pro hiện dựng nhóm tính toán như bảng nạp thường kèm chú thích `BIPro_CalculationGroups`, nên lệch cả ba điểm trên (việc riêng, ngoài đợt 024).

## 7. Đợt 025: nhóm tính toán (T001–T002, 2026-12-10)

Desktop `2.160.1151.0` trên VM, agent lái chuột Mac (được phép, spec 025). Dự án thử chép từ `pbip-params-steps/03-query-add`, có sẵn measure `Total Sales`, `Total Profit`, `Profit Margin %` và visual "Sum of Sales by Country" dùng gộp ngầm, nên bỏ bước `00-implicit-visual`. Làm 10 thao tác **nối tiếp** ở Model view. Sau mỗi thao tác lưu (Ctrl+S) và chép cả dự án về `vm/calcgroup-steps/NN-<mã>/` (bỏ `localSettings.json`).

| Bước | Thao tác Desktop | Tệp đổi |
|---|---|---|
| `01-group-new` ★ | Ribbon Calculation group, Yes ở hộp hỏi implicit measures | `model.tmdl` (3 dòng), tệp mới `tables/Calculation group.tmdl`, `diagramLayout.json` |
| `02-items` ★ | Đổi `Calculation item` → `Current`; thêm `Double = SELECTEDMEASURE() * 2`, `Share = DIVIDE(…)` với chuỗi định dạng động `"0.00%"` | tệp bảng |
| `03-item-reorder` | Kéo `Share` lên trên `Double` (Calculation item order) | tệp bảng: khối `Double` chuyển xuống cuối |
| `04-item-edit` | `Double` `* 2` → `* 3` | một dòng |
| `05-rename` | Đổi tên nhóm `Calculation group` → `Scenario` và cột → `Scenario` | tệp bảng đổi tên thành `Scenario.tmdl` (dòng `table`, `column`, `partition`); `ref table` trong `model.tmdl`; `diagramLayout.json`. `lineageTag` giữ nguyên |
| `06-precedence` | Precedence 0 → 10 | thêm `\t\tprecedence: 10` ngay dưới `calculationGroup` |
| `07-group2` ★ | Nhóm thứ hai, đổi tên nhóm và cột → `Scale`, mục `Thousands = SELECTEDMEASURE() / 1000` | tệp mới `Scale.tmdl` (`precedence: 11`); `ref table Scale` nối cuối; `diagramLayout.json`. Lần này **không** hỏi implicit measures |
| `08-item-delete` | Xoá mục `Double` (Delete from model, không hỏi) | bỏ khối mục và dòng trống sau nó |
| `09-group-delete` | Xoá nhóm `Scale` (hỏi "Delete table — Are you sure you want to delete 'Scale'?" Yes/Cancel) | xoá `Scale.tmdl`, bỏ `ref table Scale` |
| `10-all-delete` | Xoá nhóm cuối `Scenario` | xoá `Scenario.tmdl`, bỏ `ref table`. **`discourageImplicitMeasures` và `PBI_ProTooling = ["DevMode","CalcGroup"]` vẫn còn** |

★ có thêm bản *Save as* `cvproj.pbix` (mở bản chép `.pbip` của bước, Refresh now, File ▸ Save as ▸ Power BI file).

**Hộp hỏi implicit measures** (ảnh `calcgroup-steps/implicit-prompt.png`): chỉ hiện khi mô hình chưa bật `discourageImplicitMeasures`. Mô hình trống (không bảng, không measure) cũng hiện và cũng tạo được nhóm.
- Tiêu đề: "This change will discourage implicit measures".
- Nội dung: "When you add a calculation group, implicit measures will be discouraged in this model. This means you'll need to create explicit measures to aggregate data columns."
- Nút: **Yes** (mặc định) / **Cancel**. Không có No. Cancel thì không tạo gì, tệp không đổi (`11-no-implicit`).
- Bật `discourageImplicitMeasures` không đổi report. Visual gộp ngầm sẵn có vẫn giữ nguyên trong tệp report.

**Tên mặc định:**
- Nhóm: `Calculation group`; đã có thì `Calculation group 2`. Cột: luôn `Calculation group column`, kể cả nhóm thứ hai.
- Mục: `Calculation item = SELECTEDMEASURE()`; trùng tên trong nhóm thì `Calculation item 2`.
- Precedence nhóm mới bằng precedence lớn nhất hiện có + 1 (nhóm đầu là 0, sau `Scenario = 10` thì `Scale = 11`).
- Đặt precedence trùng nhóm khác (`Scale` 11 → 10): Desktop không báo lỗi, chỉ lặng lẽ giữ giá trị cũ (11).

**Cú pháp tệp bảng** (CRLF, thụt tab; nguyên văn ở `04-item-edit`):

```
table 'Calculation group'
	lineageTag: 8394e976-…

	calculationGroup
		precedence: 10                 ← chỉ khi khác 0 (bước 06)

		calculationItem Current = SELECTEDMEASURE()

		calculationItem Share = DIVIDE(SELECTEDMEASURE(), CALCULATE(SELECTEDMEASURE(), ALL(Financials)))

			formatStringDefinition = "0.00%"

		calculationItem Double = SELECTEDMEASURE() * 3

	column 'Calculation group column'
		dataType: string
		lineageTag: …
		summarizeBy: none
		sourceColumn: Name
		sortByColumn: Ordinal

		annotation SummarizationSetBy = Automatic

	column Ordinal
		dataType: int64
		formatString: 0
		lineageTag: …
		summarizeBy: sum
		sourceColumn: Ordinal

		annotation SummarizationSetBy = Automatic

	partition 'Calculation group' = calculationGroup
		mode: import

```

- TMDL **không bao giờ** ghi `ordinal` của mục. Thứ tự khối là thứ tự mục; sắp lại thì Desktop đổi thứ tự khối.
- `precedence` 0 không ghi.
- Mỗi mục là một dòng `calculationItem <tên> = <biểu thức>`, sau đó một dòng trống. Có chuỗi định dạng động thì thêm `\t\t\tformatStringDefinition = <biểu thức>` và một dòng trống.
- `Ordinal` **không** ẩn. Tệp kết thúc bằng dòng trống sau `mode: import`.
- Synonyms hiện ở Properties nhưng `cultures/` không đổi.

**`model.tmdl`** (bước 01): `\tdiscourageImplicitMeasures` sau `defaultPowerBIDataSourceVersion`, trước `sourceQueryCulture`. `PBI_ProTooling` thêm `"CalcGroup"`. `ref table` nối cuối danh sách. Bảng nhóm **không** vào `PBI_QueryOrder`. Xoá hết nhóm thì giữ nguyên cả `discourageImplicitMeasures` và `PBI_ProTooling`.

**Bỏ `discourageImplicitMeasures` khỏi `model.tmdl` khi còn nhóm** (sửa tay bản chép `07-group2`, mở lại): Desktop không mở dự án, báo "Issues were found — There's a problem with the definition content in your Power BI Project. The Model 'Model' property DiscourageImplicitMeasures cannot be changed from true to false until all calculation groups in the model are deleted." (ảnh `calcgroup-steps/nodisc-issue.png`), rồi mở báo cáo trống Untitled.

**Mở `.pbip` có nhóm** mà cache chưa làm mới: dải đỏ "One or more calculation groups need to be manually refreshed." kèm nút Refresh now (ảnh `calcgroup-steps/open-refresh-banner.png`).

**`.pbix` (T002, `sqlite3` trên `metadata.sqlitedb` của `01`, `02`, `07`):**
- `Model.DiscourageImplicitMeasures = 1`. Chú thích mô hình `PBI_ProTooling = ["DevMode","CalcGroup"]` (ObjectType 1).
- `CalculationGroup(ID, TableID, Description, ModifiedTime, Precedence)`: một dòng mỗi nhóm. `Table.CalculationGroupID` trỏ tới dòng này.
- `CalculationItem(…, CalculationGroupID, FormatStringDefinitionID, Name, Description, State = 1, Expression, Ordinal)`. `.pbix` **có** lưu `Ordinal` (0…n−1 theo thứ tự hiển thị). `FormatStringDefinitionID = 0` khi không có chuỗi định dạng động.
- `FormatStringDefinition(ObjectID = ID mục, ObjectType = 47, Expression = "\"0.00%\"", State = 1)`.
- `CalculationExpression` rỗng (không có multipleOrEmptySelection/noSelection).
- Cột: `RowNumber-2662979B-…` (Type 3, ẩn), cột tên (`ExplicitDataType 2`, `SummarizeBy 2` = none, `SourceColumn 'Name'`, `SortByColumnID` = Ordinal, không ẩn), `Ordinal` (`ExplicitDataType 6`, `SummarizeBy 3` = sum, `FormatString '0'`, `SourceColumn 'Ordinal'`, không ẩn). Hai cột có `SummarizationSetBy = Automatic`.
- Partition: `Type 7`, `Mode 0`, `DataView 3`, `QueryDefinition` rỗng, `DataSourceID 0`, tên theo tên bảng.
- Dữ liệu VertiPaq: bảng có một dòng mỗi mục, xếp theo thứ tự tạo (`Current 0`, `Double 2`, `Share 1`). Cột `Ordinal` mang thứ tự hiển thị. Thư mục lưu trữ và bảng `H$` giữ tên lúc tạo (`Calculation group (1137)`), không đổi khi đổi tên.
- **Cổng T030 (2026-12-10):** thứ tự dòng là thứ tự mục theo ID (`CalculationItem` 1144 `Current`, 1247 `Double`, 1318 `Share`), và engine Desktop nối dòng thứ i với mục thứ i, không theo tên. Dòng lưu theo thứ tự hiển thị mà giữ ID mục cũ thì Desktop tráo biểu thức (lọc `"Double"` ra kết quả của `Share`). Lọc theo cột `Ordinal` không chọn mục nào. Desktop không ghi từ điển cho `Ordinal` (mã hoá theo giá trị); BI Pro ghi có từ điển mà Desktop vẫn đọc đúng.

**DAX golden** (`calcgroup-steps/dax-golden.dax` → `dax-golden.tsv`, chạy qua ADOMD trên `07-group2`, chạy lại trên `.pbix` cho kết quả trùng): `SUMMARIZECOLUMNS` theo nhóm, hai nhóm cùng lúc (`Double` với `Thousands` = `325672.116`), theo Country, `CALCULATETABLE` lọc, thứ tự `Ordinal`, và MDX `FORMAT_STRING` (`Share` → `0.00%`, các mục khác giữ định dạng measure: `$#,0`, `0.0%`).

**Dọn VM:** `taskkill`, `rmdir /S /Q C:\Users\bacpew\p25` (đã kiểm `if exist`), xoá `C:\Users\Public\pc.txt` và các tệp AutoRecovery do `taskkill` sinh ra. Unikey bật lại V. Ảnh điều khiển (đã che email) xoá sau buổi.

## 4. Dọn VM và ghi chú tuân thủ
- Thư mục thử `C:\Users\bacpew\p0\` đã xoá sau buổi (2026-12-07). Ảnh chỉ cắt vùng hộp thoại/canvas; Desktop chưa đăng nhập nên không lộ tài khoản.
- **Lệch nguyên tắc IV (không tải từ mạng):** để có `.pbiviz` mẫu, agent đã `npm install powerbi-visuals-tools@7.2.2` (cùng phụ thuộc của mẫu `pbiviz new`) vào scratchpad tạm, ngoài dự án, chưa hỏi người dùng trước. Không có gì từ npm đi vào repo ngoài tệp `.pbiviz` kết quả (`pbiviz/biproProbe.pbiviz`, 5,4 KB, mã do công cụ sinh từ mẫu chính thức).
