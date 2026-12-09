# Research: `.pbip` ghi truy vấn, tham số và chú thích mô hình vào TMDL

Đầu vào: [spec.md](spec.md), code nhánh 023 (0.5.2). Mỗi mục: Quyết định / Lý do / Phương án đã cân nhắc.

## Hiện trạng đo trong code (2026-12-09)

- **Ghi:** `TMDLWriter.documents(for:)` (PBIXKit) chỉ dựng `model.tmdl` (không annotation), `relationships.tmdl`, `tables/*`, `cultures/*`, `roles.tmdl`. Không có khối `expression` hay `queryGroup`. Vì vậy cơ chế gộp của 023 không bao giờ thấy thay đổi ở truy vấn dùng chung, tham số hay chú thích mô hình. Test `PBIPKeepTMDLTests.editsNotInTMDL` ghi lại đúng giới hạn này.
- **Đọc khi không có `cache.abf`:** `ModelDefinition(tmdl:)` (BIPro) đã đọc khối `expression` (tên, M, mô tả `///`, nhận tham số qua `IsParameterQuery=true`) và annotation cấp 0 của `model.tmdl`, bằng một bộ tách dòng riêng trên `TMDLModel.otherDocuments`.
- **Đọc khi có `cache.abf`:** `PBIPOpener.applyTMDL` so TMDL dự án với TMDL BI Pro dựng từ cache bằng `TMDLParser.edits`. `expressions.tmdl` và `model.tmdl` nằm trong `otherDocuments`, khác nhau thì bị coi là "phần BI Pro không mang" (`unrepresented`) và bỏ qua lặng lẽ. Sửa tham số ở ngoài rồi "Áp dụng thay đổi bên ngoài" thì không có tác dụng.
- **Đổi tên truy vấn hoặc tham số:** `QueryApply` phát `dropQuery(cũ)` rồi `setQuery(mới)`. Dòng `Expression` mới có `LineageTag` mới và mất annotation cũ. Gộp ba chiều của 023 nhận ra đổi tên qua `lineageTag`, nên với cách này khối cũ bị xoá và khối mới được chèn, thay vì sửa tại chỗ.
- **Cache:** `setQuery`/`dropQuery` đã ghi bảng `Expression` (kèm annotation `PBI_NavigationStepName`, `PBI_ResultType`, ObjectType 41) và `PBI_QueryOrder`. Mỗi lần lưu dự án ghi lại `cache.abf` từ gói, nên phần cache đã đúng.

## R1. Golden Desktop có tham số và truy vấn dùng chung (T001, VM)

**Quyết định:** trên VM, mở bản chép `pbip-desktop` bằng Desktop 2.160 rồi dựng dự án `pbip-params`:

- tham số `Threshold`: Decimal number, bắt buộc, giá trị 10;
- tham số `Region`: Text, có danh sách `{"North","South"}`, mặc định `"North"`;
- truy vấn dùng chung `Countries` (tắt Enable load), M nhiều dòng `let … in` tham chiếu `Financials`, nằm trong thư mục truy vấn `Helpers`;
- bảng `Financials` không dùng tham số, để kiểm cache còn nguyên.

**Đã làm (T001, 2026-12-09):** các thao tác làm **nối tiếp** trên một dự án chép từ `pbip-desktop`, lưu và chép cả dự án về `docs/phase-p-evidence/vm/pbip-params-steps/NN-<thao-tác>/` sau mỗi thao tác. Mỗi cặp liền nhau là một mẫu golden; `03-query-add` là dự án `pbip-params`. Cách này đỡ phải mở lại dự án cho từng thao tác, và cho thêm mẫu `param-add`, `query-add`. Kết quả ở QUAN-SAT §6. Các thao tác (thứ tự thật: `first-param`, `param-add`, `query-add`, `param-value`, `param-list-value`, `query-edit`, `group-move`, `query-reorder`, `query-rename`, `query-delete`, `all-delete`):

| Mã | Thao tác trong Desktop |
|---|---|
| `param-value` | Đổi `Threshold` 10 → 20 |
| `param-list-value` | Đổi `Region` `"North"` → `"South"` (tham số có danh sách) |
| `param-add` | Thêm tham số `Limit` (Whole number, 5) |
| `query-edit` | Sửa M của `Countries` (thêm một bước) |
| `query-rename` | Đổi tên `Countries` → `CountryList` |
| `query-delete` | Xoá `Countries` |
| `all-delete` | Xoá hết truy vấn dùng chung và tham số |
| `first-param` | Trên `pbip-desktop` gốc (chưa có `expressions.tmdl`): thêm tham số đầu tiên |
| `group-move` | Chuyển `Threshold` vào thư mục `Helpers` |
| `query-reorder` | Kéo `Countries` lên trên `Threshold` trong danh sách truy vấn |

Mỗi thao tác cũng ghi Desktop có hiện dải "cần làm mới" hay "pending changes" không. Kết quả ghi vào QUAN-SAT §6 và thay các điểm `[SUY ĐOÁN]` của spec.

**Lý do:** SC-002 đòi BI Pro trùng từng byte với Desktop trên cùng thao tác. Chỉ có Desktop cho biết chỗ chèn, thứ tự, cách cập nhật `PBI_QueryOrder` và có xoá tệp `expressions.tmdl` khi rỗng hay không. Nguồn `Financials` đã có trên VM nên không cần mạng.

**Phương án đã cân nhắc:**
- Chỉ dựa vào tài liệu TMDL công khai: tài liệu không nói chỗ chèn và cách cập nhật annotation, nên không đủ cho SC-002.
- Lấy từ `.pbit` (QUAN-SAT §3): đó là JSON TOM, không phải chữ TMDL.

## R2. Bộ dựng TMDL ghi truy vấn, tham số, thư mục truy vấn, chú thích mô hình

**Quyết định:** `TMDLWriter` dựng thêm các phần sau. Cú pháp đã chốt theo T001 (QUAN-SAT §6): giả định dưới đây đúng, thêm các chi tiết in đậm.

- `expressions.tmdl` (chỉ khi mô hình có truy vấn dùng chung hoặc tham số), mỗi khối:
  ```
  /// mô tả (nếu có)
  expression <Tên> = <M một dòng>        ← hoặc `=` rồi M nhiều dòng thụt hai cấp
  	lineageTag: <GUID>
  	queryGroup: <Thư mục>                 ← nếu có
  
  	annotation PBI_NavigationStepName = Navigation
  
  	annotation PBI_ResultType = <Kiểu>
  ```
  **Thứ tự khối là thứ tự tạo (`ID` của dòng `Expression`), không theo `PBI_QueryOrder`. M nhiều dòng: `expression <Tên> =`, mỗi dòng M thêm hai tab. Khối kết thúc bằng một dòng trống. Không có truy vấn nào thì không có tệp (Desktop xoá tệp).**
- `model.tmdl`: khối `queryGroup <Thư mục>` (kèm annotation `PBI_QueryGroupOrder`), **đặt sau thuộc tính `model` và trước annotation mô hình; thư mục rỗng vẫn ghi**. Sau đó các khối `annotation <Tên> = <giá trị>`, trước `ref table`, như golden `pbip-desktop`.
- `ModelMetadata` đọc thêm `LineageTag` và annotation (ObjectType 41) của từng dòng `Expression`, cùng thứ tự dòng. Hiện chỉ có tên, M, mô tả và thư mục.

**Lý do:** gộp ba chiều của 023 chỉ thấy thay đổi nằm trong bản BI Pro dựng. Khi B (mốc lúc mở) và N (lúc lưu) đều có các khối này, mọi sửa tự đi qua đường gộp sẵn có (FR-002) mà không phải viết thêm luật gộp. `lineageTag` phải có trong B và N thì luật nhận đổi tên của 023 mới dùng được (R4).

**Phương án đã cân nhắc:** vá thẳng chữ `expressions.tmdl` theo từng `ModelEdit`. Cách này lặp lại việc của bộ gộp, và hỏng khi mở dự án không có `cache.abf`.

## R3. Chỉ ghi chú thích mô hình mà Desktop ghi

**Quyết định:** bộ dựng ghi mọi chú thích mô hình, trừ chú thích chỉ BI Pro dùng: tên bắt đầu bằng `BIPro_` (ví dụ `CalculationGroupDefinition.annotationKey`). T001 không thấy chú thích Desktop nào bị bỏ khỏi TMDL. T019 kiểm thêm bằng cách so chú thích trong `cache.abf` của golden với `model.tmdl`; tên nào có trong cache mà không có trong tệp thì vào danh sách loại trừ.

**Lý do:** FR-005. Nếu ghi chú thích riêng của BI Pro vào `model.tmdl` thì dự án Desktop bị bẩn và `git diff` có dòng lạ.

**Phương án đã cân nhắc:** danh sách cho phép (chỉ `PBI_QueryOrder`, `__PBI_TimeIntelligenceEnabled`, …). Cách này dễ sót chú thích Desktop thêm ở bản sau, và chú thích của người dùng.

## R4. Đổi tên giữ `lineageTag`: sửa dòng tại chỗ

**Quyết định:** thêm `previousName: String?` vào `ModelEdit.setQuery`. Khi `previousName` khác `nil` và dòng đó còn, `MetadataWriter` đổi `Name` của đúng dòng `Expression` đó, giữ `ID`, `LineageTag` và annotation, rồi đổi tên trong `PBI_QueryOrder`. `ModelMetadata+Edit` làm tương ứng. `QueryApply` dùng cách này thay cho `dropQuery` + `setQuery` khi đổi tên tham số, hoặc đổi tên truy vấn đang tắt nạp.

**Lý do:** FR-004. Gộp ba chiều nhận đổi tên khi mục ở B và N cùng `lineageTag`. Sửa tại chỗ thì chỉ dòng đầu khối đổi, như Desktop (R1 `query-rename`). Cách này cũng giữ `lineageTag` trong `.pbix`.

**Phương án đã cân nhắc:**
- Thêm case `renameQuery`: thêm một nhánh ở mọi `switch` trên `ModelEdit` mà không được gì hơn.
- Ghép cặp drop + set trong `MetadataWriter`: đoán ý định, dễ sai khi xoá một truy vấn và thêm một truy vấn khác cùng lúc.

## R5. Một bộ đọc cho `expression` và chú thích mô hình

**Quyết định:**
- Chuyển phần đọc `expression` và annotation cấp 0 từ `ModelDefinition` (BIPro) vào `TMDLParser` (PBIXKit). `TMDLModel` có thêm:
  - `expressions: [Expression]` gồm tên, M, mô tả, `queryGroup`, `other` (`lineageTag`, annotation của khối);
  - `modelAnnotations: [String: String]`;
  - `queryGroups`.
- `ModelDefinition(tmdl:)` đọc từ các trường này.
- `TMDLParser.edits(old:new:)` so thêm hai phần:
  - truy vấn mới hoặc M, mô tả khác → `setQuery`; truy vấn mất → `dropQuery`;
  - chú thích mô hình mới hoặc giá trị khác → `setModelAnnotation`, trừ chú thích `BIPro_` (R3). Chú thích mất → `issue` (chưa có thao tác xoá chú thích).
- Phần `other` của khối `expression` khác nhau → `issue(unrepresented: true)`, như `lineageTag` của measure.

**Lý do:**
- FR-006, FR-007: áp dụng thay đổi bên ngoài khi có cache phải ra thao tác thật, không bị bỏ là "không mang".
- Hai bộ đọc cho cùng cú pháp sẽ lệch nhau.
- Kiểm ngữ nghĩa sau gộp của 023 (`TMDLTextMerge.sameModel`) dùng `TMDLParser`. Bộ đọc hiểu `expression` thì phép kiểm cũng bao các khối này.

**Phương án đã cân nhắc:** giữ `otherDocuments` và so chữ. Không phân biệt được sửa M với khác `lineageTag`.

## R6. Khung TMDL trong BI Pro (Phase E) cũng thấy các phần mới

**Quyết định:** khung TMDL của BI Pro dựng từ `TMDLWriter`, nên sẽ có thêm `expressions.tmdl` và chú thích trong `model.tmdl`. Sửa ở khung đó đi qua `TMDLParser.edits`, nên áp dụng được `setQuery`/`dropQuery`/`setModelAnnotation` (R5). Test snapshot hiện có của bộ dựng và khung TMDL được cập nhật theo đầu ra mới.

**Lý do:** cùng một bộ dựng và bộ đọc. Không cần giao diện mới.

## R7. Cache khớp TMDL

**Quyết định:** không đổi phần ghi cache. Test FR-009: sau mỗi thao tác của SC-001, đọc lại `cache.abf` vừa lưu, dựng TMDL từ nó, so phần `expression` với `expressions.tmdl` đã lưu theo ngữ nghĩa (tên, M, mô tả, `lineageTag`). T001: đổi giá trị tham số không gây dải "cần làm mới"; Financials (không dùng tham số) vẫn có dữ liệu (QUAN-SAT §6).

## R8. So khớp golden SC-002

**Quyết định:** với mỗi bước R1, test mở bản chép của bước trước (`pbip-params-steps/NN-1-…`), làm cùng thao tác trong BI Pro, lưu, rồi so từng tệp TMDL với bước đó (`pbip-params-steps/NN-…`). Bước 01 đi từ `pbip-desktop`. Được phép khác hai thứ:
- `lineageTag` của đối tượng mới: thay mọi GUID chỉ có ở một bên bằng `<new>` trước khi so;
- chỗ Desktop tự đổi ngoài thao tác (nếu có): chỉ được bỏ qua khi QUAN-SAT §6 ghi chỗ đó, kèm tệp mẫu chứng minh Desktop cũng đổi nó khi mở rồi lưu mà không sửa gì; test liệt kê từng ngoại lệ, không bỏ qua lặng lẽ.

**Lý do:** cách đo được và lặp lại được. Không hard-code đầu ra (Hiến pháp II).
