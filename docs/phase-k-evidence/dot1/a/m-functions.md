# Kiểm kê hàm M trong PBIX mẫu

Tạo lại bằng `BIPRO_M_INVENTORY=1 swift test --filter MFunctionInventoryTests`.
Test chỉ đọc PBIX, phân tích cây cú pháp của `partitionQueries` và `expressionBodies`, rồi liệt kê lời gọi tên ngoài truy vấn và hàm thư viện được truyền dưới dạng giá trị.
Trạng thái lấy từ thư viện M, hàm nguồn của Query Editor và giá trị dựng sẵn của ngôn ngữ tại thời điểm chạy.

| Tệp | Partition | Expression |
|---|---:|---:|
| `docs/phase-f-evidence/vm-f6/f9calc-desktop.pbix` | 11 | 1 |
| `docs/phase-f-evidence/vm-f7/f7-desktop.pbix` | 3 | 0 |
| `docs/phase-f-evidence/vm-f7/f7db-desktop.pbix` | 4 | 0 |
| `docs/phase-f-evidence/vm-f7/f7sqlite-desktop.pbix` | 3 | 0 |
| `docs/phase-f-evidence/vm-f7/f9currency-desktop.pbix` | 1 | 0 |
| `docs/phase-f-evidence/vm-f9/obs-desktop.pbix` | 11 | 1 |
| `docs/phase-f2-evidence/vm-f10/bipro-f10.pbix` | 1 | 0 |
| `docs/phase-f2-evidence/vm-f10/f10-desktop.pbix` | 1 | 0 |
| `docs/phase-f2-evidence/vm-f11/f11-desktop.pbix` | 5 | 0 |
| `docs/phase-f2-evidence/vm-f12/f12-desktop.pbix` | 1 | 0 |
| `docs/phase-f2-evidence/vm-f14/f14-rle-desktop.pbix` | 1 | 0 |
| `Nhom6` | 11 | 1 |

| Hàm | Hỗ trợ | PBIX |
|---|---|---|
| `#table` | Có | docs/phase-f-evidence/vm-f7/f9currency-desktop.pbix |
| `Binary.Decompress` | Có | docs/phase-f2-evidence/vm-f11/f11-desktop.pbix |
| `Binary.FromText` | Có | docs/phase-f2-evidence/vm-f11/f11-desktop.pbix |
| `Csv.Document` | Có | Nhom6, docs/phase-f-evidence/vm-f6/f9calc-desktop.pbix, docs/phase-f-evidence/vm-f9/obs-desktop.pbix, docs/phase-f2-evidence/vm-f11/f11-desktop.pbix, docs/phase-f2-evidence/vm-f12/f12-desktop.pbix, docs/phase-f2-evidence/vm-f14/f14-rle-desktop.pbix |
| `Date.Year` | Có | Nhom6, docs/phase-f-evidence/vm-f6/f9calc-desktop.pbix, docs/phase-f-evidence/vm-f9/obs-desktop.pbix |
| `Excel.Workbook` | Có | docs/phase-f2-evidence/vm-f10/bipro-f10.pbix, docs/phase-f2-evidence/vm-f10/f10-desktop.pbix, docs/phase-f2-evidence/vm-f11/f11-desktop.pbix |
| `File.Contents` | Có | Nhom6, docs/phase-f-evidence/vm-f6/f9calc-desktop.pbix, docs/phase-f-evidence/vm-f7/f7-desktop.pbix, docs/phase-f-evidence/vm-f9/obs-desktop.pbix, docs/phase-f2-evidence/vm-f10/bipro-f10.pbix, docs/phase-f2-evidence/vm-f10/f10-desktop.pbix, docs/phase-f2-evidence/vm-f11/f11-desktop.pbix, docs/phase-f2-evidence/vm-f12/f12-desktop.pbix, docs/phase-f2-evidence/vm-f14/f14-rle-desktop.pbix |
| `Json.Document` | Có | docs/phase-f-evidence/vm-f7/f7-desktop.pbix, docs/phase-f2-evidence/vm-f11/f11-desktop.pbix |
| `List.Transform` | Có | Nhom6, docs/phase-f-evidence/vm-f6/f9calc-desktop.pbix, docs/phase-f-evidence/vm-f7/f9currency-desktop.pbix, docs/phase-f-evidence/vm-f9/obs-desktop.pbix |
| `Number.Mod` | Có | docs/phase-f-evidence/vm-f7/f9currency-desktop.pbix |
| `Number.Round` | Có | docs/phase-f-evidence/vm-f7/f9currency-desktop.pbix |
| `Odbc.DataSource` | Có | docs/phase-f-evidence/vm-f7/f7sqlite-desktop.pbix |
| `Parquet.Document` | Có | docs/phase-f-evidence/vm-f7/f7-desktop.pbix |
| `PostgreSQL.Database` | Có | docs/phase-f-evidence/vm-f7/f7db-desktop.pbix |
| `Replacer.ReplaceValue` | Có | Nhom6, docs/phase-f-evidence/vm-f6/f9calc-desktop.pbix, docs/phase-f-evidence/vm-f9/obs-desktop.pbix |
| `Splitter.SplitByNothing` | Có | docs/phase-f-evidence/vm-f7/f7-desktop.pbix |
| `Table.AddColumn` | Có | Nhom6, docs/phase-f-evidence/vm-f6/f9calc-desktop.pbix, docs/phase-f-evidence/vm-f9/obs-desktop.pbix |
| `Table.ColumnNames` | Có | Nhom6, docs/phase-f-evidence/vm-f6/f9calc-desktop.pbix, docs/phase-f-evidence/vm-f9/obs-desktop.pbix |
| `Table.ExpandListColumn` | Có | docs/phase-f-evidence/vm-f7/f7-desktop.pbix |
| `Table.ExpandRecordColumn` | Có | docs/phase-f-evidence/vm-f7/f7-desktop.pbix |
| `Table.FromList` | Có | docs/phase-f-evidence/vm-f7/f7-desktop.pbix |
| `Table.FromRows` | Có | docs/phase-f2-evidence/vm-f11/f11-desktop.pbix |
| `Table.PromoteHeaders` | Có | Nhom6, docs/phase-f-evidence/vm-f6/f9calc-desktop.pbix, docs/phase-f-evidence/vm-f9/obs-desktop.pbix, docs/phase-f2-evidence/vm-f10/bipro-f10.pbix, docs/phase-f2-evidence/vm-f10/f10-desktop.pbix, docs/phase-f2-evidence/vm-f11/f11-desktop.pbix, docs/phase-f2-evidence/vm-f12/f12-desktop.pbix, docs/phase-f2-evidence/vm-f14/f14-rle-desktop.pbix |
| `Table.ReplaceErrorValues` | Có | Nhom6, docs/phase-f-evidence/vm-f6/f9calc-desktop.pbix, docs/phase-f-evidence/vm-f9/obs-desktop.pbix |
| `Table.ReplaceValue` | Có | Nhom6, docs/phase-f-evidence/vm-f6/f9calc-desktop.pbix, docs/phase-f-evidence/vm-f9/obs-desktop.pbix |
| `Table.TransformColumnTypes` | Có | Nhom6, docs/phase-f-evidence/vm-f6/f9calc-desktop.pbix, docs/phase-f-evidence/vm-f7/f7-desktop.pbix, docs/phase-f-evidence/vm-f9/obs-desktop.pbix, docs/phase-f2-evidence/vm-f10/bipro-f10.pbix, docs/phase-f2-evidence/vm-f10/f10-desktop.pbix, docs/phase-f2-evidence/vm-f11/f11-desktop.pbix, docs/phase-f2-evidence/vm-f12/f12-desktop.pbix, docs/phase-f2-evidence/vm-f14/f14-rle-desktop.pbix |
| `Text.From` | Có | Nhom6, docs/phase-f-evidence/vm-f6/f9calc-desktop.pbix, docs/phase-f-evidence/vm-f9/obs-desktop.pbix |
| `Value.NativeQuery` | Có | docs/phase-f-evidence/vm-f7/f7db-desktop.pbix |

Số hàm thiếu theo kiểm kê: 0.
