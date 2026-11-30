# Quan sát Power BI Desktop `2.160.1151.0` — Phase K Đợt 4 (`K6 + K7`)

- **Ngày ghi:** 2026-11-29
- **Nguồn bằng chứng:** Phân tích tĩnh bằng REA (`rea@6.8.0`) trên các assembly của Power BI Desktop `2.160.1151.0` (`C:\Program Files\WindowsApps\Microsoft.MicrosoftPowerBIDesktop_2.160.1151.0_x64__8wekyb3d8bbwe\bin`).

## Bằng chứng REA

| Assembly | Evidence ID | Loại / Thành phần xác nhận |
|---|---|---|
| `Microsoft.Mashup.Document.dll` | `ev_f4efbfe7a6a12728` | `ParameterQueryHelper`, `ParameterQueryInfo`, `BinaryCombineFormula`, `BinaryParameterFormula`, `BinaryParameterCompositeSourceFormula`, `DiagnosticsManager`, `DataSourceExtractor` |
| `Microsoft.Mashup.Document.dll` | `ev_d93c0408ce8d591a` | `FolderFormula` (`Folder.Files({0})`, tham số `Path`/`path`, danh mục `File`/`Folder`) |
| `Microsoft.Mashup.Client.UI.dll` | `ev_5a630a82dfa75aa8` | `QueryDiagnosticsState`, `BasicTableProfileEvaluation`, `IntellisenseLanguageHelpers` |
| `Microsoft.Mashup.Client.UI.dll` | `ev_49f9c57948c5cf5b` | `CombineBinariesDataImporterBehavior` |

## Chi tiết hành vi chốt cho Đợt 4

### 1. K6-01 — Tham số truy vấn (`ParameterQueryHelper`, `ev_f4efbfe7a6a12728`)
- **Biểu thức M chuẩn Desktop:** `{0} meta {1}`, trong đó metadata record gồm:
  - `IsParameterQuery=true`
  - `Type="<tên kiểu>"` (`"Any"`, `"Binary"`, `"Date"`, `"DateTime"`, `"DateTimeZone"`, `"Decimal Number"`, `"Duration"`, `"Logical"`, `"Number"`, `"Text"`, `"Time"`)
  - `IsParameterQueryRequired=true` hoặc `false`
  - Khi gợi ý dạng danh sách (`List of values`): thêm `List={...}` và tuỳ chọn `DefaultValue=...`
  - Khi gợi ý dạng truy vấn (`Query`): thêm `ExpressionIdentifier=<tên truy vấn>`
  - Tham số nhị phân cho Combine Files: thêm `BinaryIdentifier=#"Sample File"` với `Type="Binary"`
- **Lưu trong PBIX:** lưu ở bảng `Expression` (`Kind = 0` M expression), bảo toàn nguyên văn `Expression` nếu tham số không bị sửa; khi thêm/sửa ghi lại `Expression` và mô tả (`Description`), `PBI_QueryOrder` giữ tên tham số.
- **Xoá tham số:** chặn khi còn truy vấn hoặc tham số khác tham chiếu tới tên tham số (trả `.hasDependents`).
- **Always allow (`View ▸ Parameters ▸ Always allow`):** bật/tắt tùy chọn cho phép chọn tham số trong các hộp thoại tham số hoá (như Filter Rows, Replace Values, Standard/Numeric, Affix, Conditional Column).

### 2. K6-02 — Data Source Settings (`DataSourceExtractor`, `ev_f4efbfe7a6a12728`)
- Quét biểu thức M của mọi truy vấn trong editor để trích xuất nguồn:
  - `File.Contents("<path>")` (nhận diện loại nguồn từ hàm bao quanh: `Csv.Document` → `.csv`, `Excel.Workbook` → `.excel`, `Json.Document` → `.json`, `Parquet.Document` → `.parquet`)
  - `Folder.Files("<path>")` → `.folder`
  - `Odbc.DataSource("...Database=<path>...")` → `.sqlite`
  - `PostgreSQL.Database("<server>", "<database>", ...)` → `.postgres`
- Đổi nguồn (`changeSource`) kiểm tra địa chỉ mới hợp lệ (không rỗng; tệp/thư mục tồn tại nếu là nguồn cục bộ) rồi cập nhật đường dẫn hoặc `(server, database)` trên toàn bộ truy vấn đang dùng nguồn đó trong cùng một giao dịch Undo.
- Thông tin đăng nhập PostgreSQL chỉ đi qua `CredentialVault`, không bao giờ ghi mật khẩu vào PBIX, log hay DTO nguồn.

### 3. K6-03 & K6-05 — New Source, Recent Sources, Enter Data & Export Results
- **New Source:** mở hộp chọn nguồn/Navigator ngay khi Power Query Editor đang mở, đưa `[LoadedTable]` vào danh sách truy vấn (1 bước Undo).
- **Recent Sources:** lưu lịch sử các nguồn đã dùng (`RecentQuerySource`, chỉ chứa địa chỉ, không chứa mật khẩu), cho chọn lại mục để nạp thêm truy vấn.
- **Enter Data:** mở hộp `EnterDataSheet` hiện có, chuyển thành truy vấn M nén Base64/Deflate chuẩn Desktop (`EnterDataTable.mQuery`) và thêm vào editor.
- **Export Results:** đánh giá đầy đủ (không cắt 1.000 dòng) truy vấn đang chọn và xuất CSV chuẩn RFC 4180 + UTF-8 BOM (`\r\n`) tái dùng bộ escape CSV của `VisualCSVExporter`.

### 4. K6-04 — `Folder.Files` & Combine Files (`FolderFormula`, `ev_d93c0408ce8d591a`; `CombineBinariesDataImporterBehavior`, `ev_49f9c57948c5cf5b`)
- `Folder.Files(path)` trả bảng 8 cột chuẩn Desktop: `Content` (Binary tải trễ `MDeferred`), `Name`, `Extension`, `Date accessed`, `Date modified`, `Date created`, `Attributes` (Record có `Hidden`, `Size`, `ReadOnly`, `Directory`, `Kind`), `Folder Path`.
- `Csv.Document`, `Excel.Workbook`, `Json.Document`, `Parquet.Document` trong `SourceFunctions` nhận cả `.binary(Data)` (từ cột `Content` / tham số nhị phân) ngoài `.text(path)`.
- **Combine Files** sinh đủ bộ truy vấn trợ giúp chuẩn Desktop trong cùng 1 giao dịch Undo:
  1. `Sample File` (`enableLoad = false`): lấy binary mẫu từ truy vấn thư mục (`Prev{i}[Content]`)
  2. `Parameter1` (tham số nhị phân `BinaryIdentifier = #"Sample File"`, `Type = "Binary"`)
  3. `Transform Sample File` (`enableLoad = false`): đọc `Parameter1` bằng `Csv.Document` (+ `PromoteHeaders`) hoặc `Excel.Workbook` (+ chọn mục `Item`/`Kind`)
  4. `Transform File` (`enableLoad = false`): hàm `(Parameter1 as binary) => ...`
  5. Truy vấn gộp: lọc tệp ẩn (`each [Attributes]?[Hidden]? <> true`), gọi `Table.AddColumn(..., "Transform File", each #"Transform File"([Content]))`, tuỳ chọn `Table.RemoveRowsWithErrors` khi `skipFilesWithErrors = true`, giữ `Source.Name` + `Transform File`, và `Table.ExpandTableColumn(..., Table.ColumnNames(#"Transform File"(#"Sample File")))`.

### 5. K7-01 — Token M, Tô màu cú pháp & Gợi ý (`IntellisenseLanguageHelpers`, `ev_5a630a82dfa75aa8`)
- `MSyntaxHighlighter.tokens(in:)` trả danh sách `MSyntaxToken(kind, utf16Range)` phủ kín toàn bộ chuỗi UTF-16 không mất ký tự kể cả khoảng trắng, chú thích `//` / `/* */`, chuỗi `""` chưa đóng, số, từ khoá M, định danh trích dẫn `#"..."`, ký hiệu, không bao giờ sập trên văn bản đang gõ dở.
- `QueryEditorState.completionItems(for:cursorUTF16Offset:)` trả gợi ý từ 4 nguồn: thư viện hàm M (`MLibrary.all` + `SourceFunctions`, kèm chữ ký `detail`), tham số (`parameters`), các bước trước của truy vấn hiện tại, và tên cột của bảng xem trước (escape sẵn `[Col]` / `[#"Col Name"]` / `#"Step Name"`).
- Nâng cấp `PlainCodeEditor` (dùng chung ở Formula Bar, Advanced Editor, Custom Column) thêm tô màu nền nhẹ theo Dark/Light Mode + cửa sổ gợi ý tự hoàn tất, vẫn tắt 100% smart quotes / text replacement (giữ nguyên bất biến NB-013).

### 6. K7-02 — Hồ sơ cột toàn bộ dữ liệu (`BasicTableProfileEvaluation`, `ev_5a630a82dfa75aa8`)
- `ColumnProfileScope`: `.preview` (tối đa 1.000 dòng, mặc định) và `.allRows` (đánh giá toàn bộ bước đang chọn ngoài luồng chính, hỗ trợ huỷ khi đổi bước/truy vấn).
- Thanh trạng thái Power Query Editor hiển thị nút chuyển giữa `Hồ sơ cột dựa trên 1.000 dòng đầu` / `Hồ sơ cột dựa trên toàn bộ dữ liệu` (`Column profiling based on top 1000 rows` / `Column profiling based on entire data set`).

### 7. K7-03 — Chẩn đoán truy vấn (`DiagnosticsManager`, `ev_f4efbfe7a6a12728`; `QueryDiagnosticsState`, `ev_5a630a82dfa75aa8`)
- 4 nút tab **Tools**: `Diagnose Step`, `Start Diagnostics`, `Stop Diagnostics`, `Diagnostic Options`.
- `Diagnose Step` đánh giá riêng bước đang chọn và đo thời gian (`Duration`), số dòng (`Int?`), lỗi (nếu có), rồi thêm truy vấn bảng chẩn đoán (`Diagnostics_Step_...`, `enableLoad = false`) để người dùng xem ngay trong lưới Power Query.
- `Start Diagnostics` / `Stop Diagnostics` ghi nhận mọi lần đánh giá preview/apply trong phiên (theo `QueryDiagnosticsOptions`), dừng ghi sẽ trả `[QueryDiagnosticRow]` và tạo bảng chẩn đoán tổng hợp (`Diagnostics_Detailed_...`) từ `diagnosticsTable(for:)`.
