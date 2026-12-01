# Bằng chứng REA — Phase O Nhóm 4 (`.pbip`, `.pbit`, `OData.Feed`, `.xlsx`)

**Ngày trích xuất:** 2026-11-30  
**Nguồn:** Power BI Desktop `2.160.1151.0` (`build/visuals-rea/WebView2Resources/minerva/scripts/desktop.export-pbip-dialog.min.js`, `build/l-out/rea/Microsoft.PowerBI.Client.Windows.dll`)

---

## 1. Cấu trúc dự án `.pbip` (Power BI Project Folder)

Chuẩn cấu trúc thư mục Power BI Desktop `2.160.1151.0`:
- `<Name>.pbip` (UTF-8 JSON):
  ```json
  {
    "$schema": "https://developer.microsoft.com/json-schemas/fabric/pbip/pbipProperties/1.0.0/schema.json",
    "version": "1.0",
    "artifacts": [
      { "report": { "path": "<Name>.Report" } }
    ],
    "settings": { "enableAutoRecovery": true }
  }
  ```
- `<Name>.Report/definition.pbir` (trỏ `datasetReference.byPath.path = "../<Name>.SemanticModel"`) + `<Name>.Report/definition/**` (chuẩn PBIR 2.1.0 / 2.15.0 đã hỗ trợ đầy đủ trong `PBIXKit`).
- `<Name>.SemanticModel/definition.pbism` (`version: "4.0"`) + `<Name>.SemanticModel/definition/*.tmdl` (chuẩn TMDL đã hỗ trợ đầy đủ trong `PBIXKit`).

---

## 2. Cấu trúc mẫu `.pbit` (Power BI Template)

Gói ZIP chuẩn Power BI Desktop (cùng phần `Report/**`, `Version`, `[Content_Types].xml` như `.pbix`):
- **KHÔNG** chứa mục `DataModel` (dữ liệu VertiPaq nhị phân) và **KHÔNG** chứa mật khẩu/thông tin đăng nhập.
- Chứa `DataModelSchema` (JSON UTF-16LE mô tả `model.tables`, `columns`, `measures`, `relationships`, `expressions` / Power Query Parameters).
- Khi nhập `.pbit`, BI Pro đọc `DataModelSchema` + báo cáo, trích các tham số Power Query (nếu có) để hỏi người dùng rồi chạy làm mới nạp dữ liệu.

---

## 3. OData v3 / v4 & Xuất Excel OOXML `.xlsx`

- **OData:** Phân tích `$metadata` (EDMX XML `EntitySet` / `EntityType` / `Property`) qua `Foundation.XMLParser`; đọc JSON OData v4 (`value` + `@odata.nextLink`) và OData v3 (`d.results` + `d.__next`) có chặn vòng lặp tối đa 500 trang.
- **Excel `.xlsx`:** Sinh tệp OOXML chuẩn bằng Swift thuần + `ZipWriter` nội bộ của `PBIXKit` (`[Content_Types].xml`, `_rels/.rels`, `xl/workbook.xml`, `xl/_rels/workbook.xml.rels`, `xl/styles.xml`, `xl/sharedStrings.xml`, `xl/worksheets/sheet1.xml`).

---

## 4. Kết quả Cổng Kiểm Chứng Thực Địa Power BI Desktop `2.160.1151.0` (2026-12-01)

Chạy kiểm mở trực tiếp trên Windows 11 VM với Power BI Desktop `2.160.1151.0` (`PBIDesktop.exe`):

1. **`PhaseO_Financials.pbix` (0 lỗi):** Mở sạch; bảng mẫu `Financials` (16 cột + 3 measure) hiện trên Data pane; biểu đồ `Sales by Country (0.4 Beta)` vẽ đủ 5 cột dữ liệu VertiPaq/DAX kèm Subtitle, Divider và Drop Shadow (`desktop-2160-pbix-gate.png`).
2. **`PhaseO_Project.pbip` (0 lỗi):** Power BI Desktop nhận diện trực tiếp `(Power BI Project)`, nạp bảng `Financials` từ `PhaseO_Project.SemanticModel/definition/*.tmdl` và vẽ bố cục PBIR từ `PhaseO_Project.Report/definition/**` không một lỗi cảnh báo nào.
3. **`PhaseO_Template.pbit` (0 lỗi sau khi vá thực địa chuẩn OPC/TOM):**
   - Lần thử đầu báo *"Unable to open template (encrypted or corrupted)"* do 4 điểm lệch chuẩn OPC/TOM:
     1. `Version` phải là UTF-16LE không BOM (`"1.32"`, `31 00 2e 00 33 00 32 00`), không phải UTF-8.
     2. `DataModelSchema` phải là UTF-16LE **không BOM** (như `Settings`/`Metadata`).
     3. `[Content_Types].xml` bắt buộc thay `<Override PartName="/DataModel" .../>` bằng `<Override PartName="/DataModelSchema" ContentType="" />`.
     4. `columns[].dataType` phải là tên chuỗi TOM (`tmdlName`: `"string"`, `"double"`, `"int64"`, `"dateTime"`, …) kèm `sourceColumn` và mảng `partitions` M hợp lệ.
   - Sau khi sửa trong `Sources/PBIXKit/PBIT/PBITPackage.swift`, `PhaseO_Template.pbit` mở sạch **0 lỗi** tạo tài liệu mới `Untitled` có đủ bảng `Financials` và visual (`desktop-2160-pbit-gate.png`).
