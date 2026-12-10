# Hợp đồng: truy vấn, tham số, chú thích mô hình trong TMDL

Cú pháp đã chốt theo quan sát T001 (QUAN-SAT §6, golden `vm/pbip-params-steps/`).

## Bộ dựng (`TMDLWriter.documents(for:)`)

- **W1.** Có ít nhất một truy vấn dùng chung hoặc tham số thì có tài liệu `expressions.tmdl` (cạnh `model.tmdl`). Không có thì không có tài liệu đó, và lưu dự án xoá tệp cũ (Desktop xoá tệp ở bước `11-all-delete`).
- **W2.** Mỗi truy vấn là một khối `expression <tên> = …`:
  - tên đặt trong nháy theo quy tắc `TMDLWriter.name`;
  - M một dòng ghi sau `= `; M nhiều dòng ghi `expression <tên> =`, rồi mỗi dòng M thêm hai tab (thụt lề của M giữ sau hai tab);
  - mô tả là các dòng `///` ngay trên;
  - mục con: `lineageTag`, `queryGroup` (nếu có), dòng trống, rồi từng annotation (`PBI_NavigationStepName`, `PBI_ResultType`, theo thứ tự `ID`) cách nhau một dòng trống;
  - khối kết thúc bằng một dòng trống; không thêm dòng trống giữa các khối.
- **W3.** Thứ tự khối theo `ID` của dòng `Expression` (thứ tự tạo), không theo `PBI_QueryOrder`.
- **W4.** `model.tmdl` có chú thích mô hình (trừ loại trừ ở data-model và chú thích có giá trị nhiều dòng: chưa quan sát cách Desktop ghi, chỉ giữ trong cache; cùng quy tắc cho annotation của `expression`), mỗi cái một khối `annotation`, cách nhau một dòng trống, sau thuộc tính `model`, trước `ref table`. Khối `queryGroup <Tên>` (dòng trống, `\tannotation PBI_QueryGroupOrder = <n>`, dòng trống) đứng trước annotation mô hình, sau thuộc tính `model`; thư mục rỗng vẫn ghi.
- **W5.** Bộ dựng là hàm thuần của `ModelMetadata`: cùng mô hình thì cùng chữ.

## Bộ đọc (`TMDLParser`)

- **P1.** `parse(writer(m))` đọc lại đủ tên, M, mô tả, `queryGroup`, `lineageTag` của mọi truy vấn và mọi chú thích mô hình đã ghi (vòng tròn).
- **P2.** Đọc được mọi bản ở `pbip-params-steps/*` mà không lỗi.
- **P3.** `edits(old:new:)` cho thao tác như sau:

| Khác biệt `old` → `new` | Thao tác | Ghi chú |
|---|---|---|
| Truy vấn mới | `setQuery(name, expression, description)` | `other` không rỗng (ngoài `lineageTag`, annotation Desktop) → `issue` |
| Truy vấn mất | `dropQuery(name)` | Khi tài liệu chứa nó còn trong `new`; hoặc tệp `expressions.tmdl` vắng hẳn mà `PBI_QueryOrder` của `new` có và không còn tên (Desktop xoá tệp khi xoá truy vấn cuối, bước 11). Vắng cả tệp lẫn `PBI_QueryOrder` là dự án 0.5.x: không xoá (review 024) |
| M hoặc mô tả khác | `setQuery` | |
| Cùng `lineageTag`, khác tên | `setQuery(…, previousName: tên cũ)` | |
| `queryGroup` khác (thư mục của truy vấn; thêm, xoá, đổi tên khối `queryGroup`; mô tả `///`; `PBI_QueryGroupOrder`) | `syncQueryMetadata(expressionsOnly: true)` sau mọi `setQuery`/`dropQuery` (T031): chỉ đổi nhóm và thư mục của truy vấn dùng chung, giữ thư mục, mô tả, cờ refresh của bảng | Dòng con khác trong khối `queryGroup`: `issue(unrepresented: true)`. Dự án 0.5.x (không `PBI_QueryOrder`): `issue`, không áp dụng |
| `other` khác (`lineageTag`, annotation khối) | — | `issue(unrepresented: true)` |
| Chú thích mô hình mới hoặc giá trị khác | `setModelAnnotation` | Bỏ qua tên `BIPro_` |
| Chú thích mô hình mất | `removeModelAnnotation(name)` khi `model.tmdl` mới có `PBI_QueryOrder` (T032) | Không có `PBI_QueryOrder` (dự án 0.5.x chưa ghi chú thích): `issue(unrepresented: true)` |

## Lưu dự án (gộp 023, không đổi luật)

- **M1.** Mở rồi lưu không sửa: mọi tệp TMDL trùng từng byte, trên `pbip-desktop`, `pbip-params`, có và không có `cache.abf`.
- **M2.** Mỗi bước R1 làm trong BI Pro trên bản chép bước trước cho tệp TMDL trùng bước đó của Desktop, sau khi thay GUID mới bằng `<new>` (SC-002).
- **M3.** Đổi tên truy vấn giữ `lineageTag` cũ; chỉ dòng đầu khối (và `PBI_QueryOrder`) đổi.
- **M4.** TMDL lưu ra và `cache.abf` lưu cùng lần có cùng tập truy vấn: tên, M, mô tả, `lineageTag` (FR-009).
