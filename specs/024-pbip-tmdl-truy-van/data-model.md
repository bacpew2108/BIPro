# Data model: đợt 024

Chỉ ghi phần thêm hoặc đổi. Thực thể của đợt 023 (`TMDLEntry`, `TMDLDocumentTree`, `TMDLMergeOutcome`) không đổi.

## `TMDLModel.Expression` (PBIXKit, mới)

| Trường | Kiểu | Ghi chú |
|---|---|---|
| `name` | `String` | Tên đã bỏ nháy và thoát `''`. |
| `expression` | `String` | M nguyên văn; nhiều dòng thì giữ thụt lề như `expressionText` (đợt 022). |
| `description` | `String?` | Từ các dòng `///` ngay trên. |
| `queryGroup` | `String?` | Thuộc tính `queryGroup:`. |
| `other` | `[String: String]` | `lineageTag`, annotation của khối và thuộc tính khác. So khác nhau thì là `unrepresented`. |
| `isParameter` | `Bool` (tính) | `IsParameterQuery=true` trong `meta`. |
| `path`, `line` | | Để báo lỗi. |

## `TMDLModel` (thêm)

- `expressions: [Expression]`: theo thứ tự trong tệp.
- `modelAnnotations: [Annotation]` (tên, giá trị, theo thứ tự tệp): annotation cấp 0 của tài liệu `model`.
- `queryGroups: [String]`: khối `queryGroup` của `model.tmdl`, theo thứ tự tệp.

`otherDocuments` vẫn giữ để biết phần khác của `model.tmdl`, `database.tmdl` bị sửa. Khi so, bỏ các dòng đã đọc thành trường riêng.

## `ModelMetadata` (thêm)

- `expressionLineageTags: [String: String]`: tên → `Expression.LineageTag`.
- `expressionAnnotations: [String: [Annotation]]`: annotation ObjectType 41 của từng `Expression`, theo `ID`.
- `expressions` giữ thứ tự `ID` (đã có). Bộ dựng dùng đúng thứ tự này (T001: Desktop xếp khối theo thứ tự tạo).

## `ModelEdit.setQuery` (đổi)

`setQuery(name:expression:description:previousName:)`, trong đó `previousName: String? = nil`.

| Trạng thái | Kết quả |
|---|---|
| `previousName == nil`, tên đã có | Sửa M, mô tả (như cũ). |
| `previousName == nil`, tên chưa có | Thêm dòng mới: `LineageTag` mới, annotation `PBI_NavigationStepName`, `PBI_ResultType` (như cũ). |
| `previousName` có và dòng `previousName` còn | Đổi `Name` của dòng đó, giữ `ID`, `LineageTag`, annotation. Đổi tên trong `PBI_QueryOrder`, rồi sửa M, mô tả. |
| `previousName` có nhưng không còn dòng đó | Lỗi `ModelEditError`, không áp dụng. |
| Tên mới trùng truy vấn hoặc bảng khác | Lỗi `ModelEditError` (như hiện nay khi trùng). |

## Chú thích mô hình được ghi ra TMDL

Mọi khoá của `modelAnnotations`, trừ tên bắt đầu bằng `BIPro_` và các tên T019 thấy có trong cache mà Desktop không ghi ra `model.tmdl` (research R3).
