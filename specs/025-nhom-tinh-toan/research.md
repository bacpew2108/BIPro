# Research: Nhóm tính toán thật như Power BI Desktop

Đầu vào: [spec.md](spec.md), code `main` 0.5.3 (`562e239`). Mỗi mục gồm Quyết định, Lý do và Phương án đã cân nhắc.

## Hiện trạng đo trong code (2026-12-10)

- **Tạo/sửa trong app.** `DocumentState.upsertCalculationGroup` (`ModelEditor+PhaseL.swift`) gửi một chuỗi thao tác:
  - `addTable`/`replaceTable` với bảng nạp thường hai cột (`<cột>` chuỗi, `Ordinal` số nguyên), cột `Ordinal` ẩn, sắp theo `Ordinal`;
  - `.upsertCalculationGroup`, thao tác này chỉ ghi chú thích mô hình `BIPro_CalculationGroups` (JSON).

  Bảng có phân vùng M rỗng và vào `PBI_QueryOrder` như mọi bảng nạp.
- **Xoá.** `.deleteCalculationGroup` (bỏ mục khỏi JSON, hết mục thì xoá chú thích) cộng `.dropTable`.
- **Đọc `.pbix`.** `ModelMetadata(sqlite:)` đọc `CalculationGroup` + `CalculationItem` (+ `FormatStringDefinition`) của Desktop, rồi ghép đè bằng JSON `BIPro_CalculationGroups`.
  - Tên cột nhóm lấy theo cột hiện đầu tiên của bảng. Desktop không ẩn `Ordinal` (golden `pbip-calcgroup`), nên cách này đúng chỉ khi cột chuỗi đứng trước.
- **TMDL.**
  - `TMDLWriter.tableDocument` đã ghi khối `calculationGroup`, nhưng luôn có `precedence:` và `ordinal:`; golden không có hai dòng này. Cột và phân vùng vẫn ghi như bảng nạp.
  - `TMDLParser` coi `calculationGroup` là khối không hiểu (`opaque`), nên không đọc và không ra thao tác.
  - `ModelDefinition(tmdl:)` và `ModelBuilder` không biết nhóm tính toán.
- **Engine.** `Catalog` nhận `metadata.calculationGroupDefinitions`. Đã có `SELECTEDMEASURE*`, `ISSELECTEDMEASURE`, precedence, chuỗi định dạng động (`CalculationGroupDAXTests`, tự viết, chưa có golden Desktop).
- **Có sẵn để dùng lại.** `MetadataWriter.addCalculatedTable` thêm bảng như bảng nạp rồi gọi `TableMetadataWriter.markCalculatedTable` để đổi dòng TOM sang dạng bảng tính toán. Nhóm tính toán làm theo đúng mẫu này.

## R1. Quan sát Desktop (T001, VM)

**Quyết định:** trên VM, chép `docs/phase-p-evidence/vm/pbip-params-steps/03-query-add` (đã có `Financials`).

- Golden đã có measure `Total Sales`, `Total Profit`, `Profit Margin %`, nên không cần thêm measure.
- Làm các thao tác **nối tiếp**. Sau mỗi thao tác:
  - lưu dự án;
  - chép cả dự án kèm `.pbi/cache.abf` (`xcopy /E /I /Y /H`) về `docs/phase-p-evidence/vm/calcgroup-steps/NN-<mã>/`;
  - ở các bước đánh dấu ★, *Save as* thêm một bản `.pbix` vào cùng thư mục.

| Mã | Thao tác trong Desktop |
|---|---|
| `00-implicit-visual` | Thêm một table visual dùng `Financials[Sales]` gộp ngầm (để xem nó ra sao khi bật `discourageImplicitMeasures`) |
| `01-group-new` ★ | Model view ▸ Calculation group, trả lời Yes ở câu hỏi implicit measures (lặp lại golden `pbip-calcgroup`, lần này có measure và cache) |
| `02-items` ★ | Đổi tên mục thành `Current`; thêm `Double = SELECTEDMEASURE() * 2`; thêm `Share` = `DIVIDE(SELECTEDMEASURE(), CALCULATE(SELECTEDMEASURE(), ALL(Financials)))`, chuỗi định dạng động `"0.00%"` |
| `03-item-reorder` | Kéo `Share` lên trước `Double` |
| `04-item-edit` | Sửa biểu thức `Double` thành `* 3` |
| `05-rename` | Đổi tên nhóm thành `Scenario`, cột thành `Scenario` |
| `06-precedence` | Đặt precedence của `Scenario` = 10 |
| `07-group2` ★ | Thêm nhóm thứ hai `Scale` (precedence 0) có mục `Thousands = SELECTEDMEASURE() / 1000` |
| `08-item-delete` | Xoá mục `Double` |
| `09-group-delete` | Xoá nhóm `Scale` |
| `10-all-delete` | Xoá nhóm `Scenario`: xem `PBI_ProTooling` và `discourageImplicitMeasures` còn không |
| `11-no-implicit` | Trên một bản chép mới của `03-query-add`, tạo nhóm và trả lời **No**: ghi Desktop làm gì |

Ngoài ra ghi lại:
- chữ trong hộp hỏi implicit measures (tiêu đề, nội dung, nút);
- Desktop có cho tạo nhóm trên dự án không có measure không;
- `model.tmdl` bị bỏ `discourageImplicitMeasures` khi còn nhóm thì Desktop làm gì khi mở;
- tên mặc định Desktop đặt cho mục thứ hai khi bấm thêm mục;
- Desktop có cho hai nhóm cùng precedence không.

**Truy vấn DAX golden:** ở bước `07-group2`, chạy trong DAX query view:
- `EVALUATE SUMMARIZECOLUMNS('Scenario'[Scenario], "v", [Total Sales])`;
- truy vấn tương tự có thêm `'Scale'[Scale]`;
- một truy vấn lọc `Financials[Country]`;
- một truy vấn đọc `FORMAT` qua mục `Share`.

Chép kết quả vào `calcgroup-steps/dax-golden.tsv`. Kết quả ghi vào QUAN-SAT §7 và thay các chỗ `[SUY ĐOÁN]` trong hợp đồng.

**Đọc `.pbix` golden trên Mac:** dùng bộ đọc của PBIXKit (`ModelMetadata`, `ABF`/VertiPaq) và `sqlite3` trên bản chép `metadata.sqlitedb`. Cần lấy:
- các dòng `CalculationGroup`, `CalculationItem`, `FormatStringDefinition`;
- `Partition.Type`, `QueryDefinition`;
- `Column.Type`, `SourceColumn`, `IsHidden`, `SortByColumnID`;
- `Table.CalculationGroupID`, `Model.DiscourageImplicitMeasures`;
- chú thích `PBI_ProTooling`;
- `StorageFolder`/`ColumnStorage` của bảng nhóm (có dữ liệu hay không, số dòng).

**Lý do:** SC-001 đòi trùng từng byte với Desktop trên cùng thao tác. Chỉ Desktop cho biết dạng `.pbix` và các quy tắc `ordinal`/`precedence`/xoá. Làm nối tiếp như đợt 024 thì mỗi cặp liền nhau là một mẫu.

**Đã cân nhắc:** mỗi thao tác một bản chép riêng. Bỏ vì phải mở lại dự án mỗi lần, chậm gấp đôi mà không thêm thông tin.

## R2. Ghi `.pbix`: nhóm tính toán là một thao tác của PBIXKit

**Quyết định:** đổi nghĩa `.upsertCalculationGroup(previousName:group:)` và `.deleteCalculationGroup(tableName:)` trong `MetadataWriter`.

- **Upsert, nhóm chưa có:**
  1. `addTable` với hai cột dựng từ các mục (cột nhóm: chuỗi tên mục; `Ordinal`: số nguyên), không vào `PBI_QueryOrder`;
  2. gọi `TableMetadataWriter.markCalculationGroup(table, group)`.
- **Upsert, nhóm đã có:** `replaceTable` giữ ID và `LineageTag` rồi đánh dấu lại. Đổi tên thì đổi tên bảng tại chỗ trước.
- **`markCalculationGroup`** (đã chốt theo golden `.pbix`, hợp đồng T3):
  - thêm dòng `CalculationGroup` (`TableID`, `Precedence`) và gán `Table.CalculationGroupID`;
  - mỗi mục một dòng `CalculationItem` (`Name`, `Expression`, `Ordinal` 0…n−1, `FormatStringDefinitionID`, `State = 1`); chuỗi định dạng động một dòng `FormatStringDefinition` (`ObjectType = 47`);
  - `Partition.Type = 7`, `Mode = 0`, `DataView = 3`, `QueryDefinition` rỗng, `DataSourceID = 0`;
  - cột nhóm `SourceColumn = Name`, `SummarizeBy` none, sắp theo `Ordinal`; cột `Ordinal` `SourceColumn = Ordinal`, `SummarizeBy` sum, `FormatString '0'`; cả hai không ẩn.
- **Lần đầu có nhóm:** nối `"CalcGroup"` vào chú thích mô hình `PBI_ProTooling` khi thiếu; chưa có chú thích thì tạo `["CalcGroup"]`.
- **Delete:** bỏ dòng `CalculationItem`, `FormatStringDefinition`, `CalculationGroup` rồi `dropTable`. Nhóm cuối mất thì vẫn giữ `PBI_ProTooling` và `discourageImplicitMeasures` (T001 `10-all-delete`).
- **Kiểm sau ghi:** `PBIXWriter` kiểm sau khi ghi rằng nhóm đọc lại đủ mục và không còn chú thích `BIPro_CalculationGroups`.

**Lý do:**
- Giữ cách lưu ở một nơi trong PBIXKit, test được không cần app.
- Dùng lại đường thêm/thay bảng nên dữ liệu VertiPaq của hai cột đã đúng dạng bảng nạp. T002 xác nhận Desktop có lưu dữ liệu cho bảng nhóm (một dòng mỗi mục, cột `Ordinal` mang thứ tự hiển thị).
- Mẫu `markCalculatedTable` đã qua golden Desktop.

**Đã cân nhắc:**
- App gửi `addTable` + `updateColumn` + đánh dấu như hiện nay. Bỏ vì ba thao tác rời dễ lệch nhau, và bộ đọc TMDL (R5) cũng cần một thao tác duy nhất.
- Ghi dòng TOM từ đầu không qua `addTable`. Bỏ vì phải làm lại phần lưu trữ VertiPaq.

## R3. Mô hình trong bộ nhớ và app

**Quyết định:**
- `ModelMetadata+Edit` áp `.upsertCalculationGroup` và `.deleteCalculationGroup` lên mô hình trong bộ nhớ: bảng, hai cột, định nghĩa, `PBI_QueryOrder`, `PBI_ProTooling`. Như vậy hai đường bộ nhớ và ghi tệp cho cùng kết quả (mẫu test `inMemoryDropMatchesWriter` của 024).
- `DocumentState.upsertCalculationGroup`/`deleteCalculationGroup` chỉ gửi thao tác nhóm, cộng `.setDiscourageImplicitMeasures(true)` khi người dùng đồng ý (R7). Hoàn tác vẫn qua `modelEditor.apply`.

**Lý do:** một nguồn sự thật cho cách lưu. App không tự dựng bảng.

## R4. Ghi TMDL

**Quyết định:** `TMDLWriter.tableDocument` với bảng là nhóm tính toán ghi theo golden `pbip-calcgroup`:
- khối `calculationGroup` đứng ngay sau `lineageTag` của bảng, cách một dòng trống;
- `precedence:` chỉ ghi khi khác 0, ngay dưới dòng `calculationGroup` (hợp đồng T1);
- mỗi mục là `calculationItem <tên> = <biểu thức>` rồi một dòng trống, theo thứ tự `Ordinal`. Không bao giờ ghi `ordinal`. `formatStringDefinition` ghi sâu hơn mục một mức, sau dòng trống của mục;
- cột nhóm và `Ordinal` theo golden (`sourceColumn`, `sortByColumn`, `formatString: 0`, `summarizeBy`, annotation `SummarizationSetBy`);
- `partition <bảng> = calculationGroup` với `mode: import`;
- `model.tmdl` có `discourageImplicitMeasures` (thuộc tính mô hình, chỗ theo golden) và `PBI_ProTooling` (chú thích mô hình bình thường của 024);
- bảng nhóm không ở trong `PBI_QueryOrder`.

**Lý do:** golden `calcgroup-steps/01…10` phủ mọi thao tác. Gộp ba chiều của 023 tự giữ phần không đổi.

## R5. Đọc TMDL

**Quyết định:**
- `TMDLParser` đọc khối `calculationGroup` thành `TMDLTable.calculationGroup` (`precedence`, các mục: tên, biểu thức một hoặc nhiều dòng, `formatStringDefinition`, mô tả `///`). Thứ tự mục là thứ tự khối; dòng `ordinal` nếu có (tệp do công cụ khác ghi) thì dùng để sắp. Khối này không còn nằm trong `opaque`.
- `edits(old:new:)` so định nghĩa nhóm: khác thì ra `.upsertCalculationGroup`, bảng nhóm mất thì ra `.deleteCalculationGroup`. Thuộc tính con chưa hiểu thì ra issue `unrepresented` như 024.
- `ModelDefinition(tmdl:)` mang `calculationGroupDefinitions`. `ModelBuilder` dựng bảng nhóm bằng `.upsertCalculationGroup` (dữ liệu từ các mục), không bằng phân vùng M.

**Lý do:** mở dự án không có cache phải có nhóm (FR-005). Thay đổi ngoài phải áp được (FR-008). Dùng lại khung `edits` của 024.

## R6. Tên cột nhóm khi đọc `.pbix`

**Quyết định:** `ModelMetadata` lấy cột nhóm là cột có `SourceColumn = 'Name'` của bảng. Không có cột đó (tệp lạ) thì lấy cột chuỗi đầu tiên không phải `Ordinal`.

**Lý do:** Desktop không ẩn `Ordinal`. Lấy cột hiện đầu tiên có thể chọn nhầm `Ordinal` khi thứ tự cột khác.

## R7. Câu hỏi implicit measures và tên mặc định

**Quyết định:**
- Thêm `ModelEdit.setDiscourageImplicitMeasures(Bool)`, ghi `Model.DiscourageImplicitMeasures`.
- Trình soạn: nếu mô hình chưa bật thì hiện hộp hỏi với chữ của Desktop (QUAN-SAT §7). Hai nút **Yes / Cancel**. Yes thì gửi kèm thao tác bật rồi tạo nhóm; Cancel thì không tạo gì. Mô hình đã bật thì không hỏi.
- Tên mặc định: nhóm `Calculation group`, trùng thì `Calculation group 2`, `3`…; cột luôn `Calculation group column`; mục `Calculation item` = `SELECTEDMEASURE()`, trùng trong nhóm thì `Calculation item 2`, `3`…
- Precedence nhóm mới = precedence lớn nhất hiện có + 1 (0 nếu chưa có nhóm). Đặt precedence trùng nhóm khác thì không nhận, giữ giá trị cũ, như Desktop.

**Lý do:** FR-004, FR-010. Thêm thao tác riêng để hoàn tác được và áp được từ TMDL (thuộc tính `discourageImplicitMeasures` đổi ngoài). Tắt thuộc tính khi còn nhóm thì Desktop từ chối mở dự án (QUAN-SAT §7). BI Pro cũng không nhận: thao tác bị từ chối, TMDL như vậy ra issue.

## R8. Chuyển nhóm dạng cũ

**Quyết định:**
- `ModelMetadata` thêm `legacyCalculationGroupTables`: tên các nhóm chỉ có trong chú thích `BIPro_CalculationGroups`, không có dòng `CalculationGroup`.
- Thêm `ModelEdit.convertLegacyCalculationGroups`. Writer làm, với mỗi nhóm dạng cũ:
  1. bỏ bảng khỏi `PBI_QueryOrder`;
  2. `markCalculationGroup` trên bảng sẵn có (giữ ID, `LineageTag`, dữ liệu);
  3. xoá chú thích cũ.
- `DocumentSaver` chèn thao tác này vào lần lưu kế tiếp khi `legacyCalculationGroupTables` không rỗng, cho mọi định dạng lưu (`.pbix`, `.pbip`, Lưu thành).
- Mở tệp không đánh dấu tài liệu đã sửa.

**Lý do:** đã chốt ở clarify (tự chuyển ở lần lưu kế tiếp, không hỏi). Giữ ID và `LineageTag` để visual và Git không thấy bảng mới.

**Đã cân nhắc:** chuyển ngay khi mở (đánh dấu đã sửa). Bỏ vì đổi tệp khi người dùng chỉ xem.

## R9. Golden DAX và quy tắc so khớp

**Quyết định:** đưa `dax-golden.tsv` (T001) vào `CalculationGroupDAXTests` dưới `BIPRO_HEAVY=1`. Chạy trên `.pbix` golden `07-group2` của Desktop và trên bản BI Pro tạo cùng thao tác. So theo `docs/PHASE_B_PLAN.md` §5.3.

**Lý do:** SC-003. Test hiện có chỉ tự viết, chưa có số Desktop.

## R10. GUID và so từng byte

**Quyết định:** như đợt 024, test so TMDL sau khi thay `lineageTag` của đối tượng mới (bảng nhóm, hai cột) bằng GUID của golden. Mọi dòng khác so nguyên byte, CRLF.

**Lý do:** GUID mới là ngẫu nhiên, Desktop cũng sinh mới. Đây là ngoại lệ duy nhất SC-001 cho phép.
