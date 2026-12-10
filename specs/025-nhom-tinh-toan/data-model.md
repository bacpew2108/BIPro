# Data model: Nhóm tính toán thật

## Đã có (giữ nguyên)

- `ModelMetadata.CalculationGroupDefinition`: `tableName`, `columnName`, `precedence`, `items`. Vẫn `Codable` để đọc JSON dạng cũ.
- `ModelMetadata.CalculationItemDefinition`: `name`, `expression`, `ordinal`, `formatStringExpression`.
- `ModelMetadata.calculationGroupDefinitions`, `calculationGroups`, `discourageImplicitMeasures`.

## Thêm hoặc đổi

| Chỗ | Trường / thao tác | Ý nghĩa |
|---|---|---|
| `ModelMetadata` | `legacyCalculationGroupTables: [String]` | Nhóm chỉ có trong chú thích `BIPro_CalculationGroups`, chưa có dòng `CalculationGroup` (R8) |
| `ModelMetadata` | cách lấy `columnName` | Cột có `SourceColumn = 'Name'` (R6) |
| `ModelEdit` | `.upsertCalculationGroup(previousName:group:)` | Đổi nghĩa: thêm/thay bảng + đánh dấu nhóm thật, không ghi chú thích (R2) |
| `ModelEdit` | `.deleteCalculationGroup(tableName:)` | Đổi nghĩa: bỏ dòng TOM của nhóm và bảng (R2) |
| `ModelEdit` | `.setDiscourageImplicitMeasures(Bool)` | Mới (R7) |
| `ModelEdit` | `.convertLegacyCalculationGroups` | Mới, chèn khi lưu (R8) |
| `TableMetadataWriter` | `markCalculationGroup(_:group:)` | Mới, theo mẫu `markCalculatedTable` (R2) |
| `TMDLTable` | `calculationGroup: TMDLCalculationGroup?` | Mới: `precedence`, `items` (tên, biểu thức, `ordinal`, `formatStringDefinition`, mô tả) (R5) |
| `ModelDefinition` | `calculationGroups: [CalculationGroupDefinition]` | Mới: dựng nhóm khi không có cache (R5) |

## Quy tắc

- **Tên.** Tên nhóm là tên bảng, nên phải khác mọi bảng khác (không phân biệt hoa thường). Trong một nhóm, tên mục phải khác nhau.
- **Mục.** Mỗi nhóm có ít nhất một mục.
- **`ordinal`.** Theo thứ tự hiển thị, liên tục từ 0. `.pbix` lưu ở `CalculationItem.Ordinal`; TMDL không ghi, thứ tự khối là thứ tự hiển thị (QUAN-SAT §7).
- **Precedence.** Nhóm có precedence cao hơn được áp ở ngoài cùng (đã có trong engine). Nhóm mới lấy lớn nhất + 1 (0 nếu là nhóm đầu). Hai nhóm không được cùng precedence: Desktop không nhận giá trị trùng và giữ giá trị cũ (QUAN-SAT §7).
- **Không vào `PBI_QueryOrder`.** Bảng nhóm tính toán không bao giờ có trong `PBI_QueryOrder`.
- **Chú thích dạng cũ.** Sau khi lưu bằng bản mới, `BIPro_CalculationGroups` không còn trong tệp.

## Chuyển trạng thái của một nhóm

```text
(chưa có) --upsert--> nhóm thật --upsert--> nhóm thật (cùng ID bảng, LineageTag)
nhóm thật --delete--> (không còn)
dạng cũ (bảng nạp + JSON) --lưu: convertLegacy--> nhóm thật (giữ ID bảng, LineageTag, dữ liệu)
```
