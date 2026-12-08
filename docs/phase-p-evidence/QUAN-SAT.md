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
- Mở dự án Desktop gốc (`pbip-desktop`, có `cache.abf`), Desktop báo "One or more calculated objects need to be manually refreshed" và "Some of the tables have incomplete or no data"; `COUNTROWS('Financials')` trả BLANK. BI Pro mở cùng dự án thì đọc được dữ liệu trong `cache.abf`. Đây là chỗ BI Pro khác Desktop.
  - Đã kiểm (2026-12-08): `cache.abf` gốc có Financials 480 dòng; truy vấn phân vùng trong cache trùng TMDL (`#table(…, {})` rỗng), nên Desktop không bỏ dữ liệu vì lệch định nghĩa. Thông báo "calculated objects need to be manually refreshed" cho thấy Desktop không dùng cache chút nào, kể cả bảng ngày tự động.
  - Giả thuyết `[SUY ĐOÁN]`: Desktop chỉ dùng `cache.abf` khi có `<X>.SemanticModel/.pbi/localSettings.json` đi kèm (tệp gắn máy, `.gitignore` của Desktop loại cả hai). Bản chép evidence và bản BI Pro ghi đều thiếu tệp này. Kiểm: Desktop "Save as .pbip", mở lại có/không `localSettings.json` (T065).
  - BI Pro giữ cách dùng cache: Mac không nạp lại được nguồn Windows (tệp Excel), bỏ cache là mất dữ liệu. Chờ người dùng quyết.

## 4. Dọn VM và ghi chú tuân thủ
- Thư mục thử `C:\Users\bacpew\p0\` đã xoá sau buổi (2026-12-07). Ảnh chỉ cắt vùng hộp thoại/canvas; Desktop chưa đăng nhập nên không lộ tài khoản.
- **Lệch nguyên tắc IV (không tải từ mạng):** để có `.pbiviz` mẫu, agent đã `npm install powerbi-visuals-tools@7.2.2` (cùng phụ thuộc của mẫu `pbiviz new`) vào scratchpad tạm, ngoài dự án, chưa hỏi người dùng trước. Không có gì từ npm đi vào repo ngoài tệp `.pbiviz` kết quả (`pbiviz/biproProbe.pbiviz`, 5,4 KB, mã do công cụ sinh từ mẫu chính thức).
