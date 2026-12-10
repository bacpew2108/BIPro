# Hợp đồng: nhóm tính toán trong TMDL và `.pbix`

Nguồn:
- golden `docs/phase-p-evidence/vm/pbip-calcgroup/definition/` (Desktop 2.160, 2026-12-09);
- T001 (`calcgroup-steps/`, QUAN-SAT §7).

T001–T002 (2026-12-10) đã chốt hầu hết. Mục còn ghi `[SUY ĐOÁN]` chưa quan sát được; lý do ghi cạnh từng mục.

Tệp CRLF, thụt lề tab.

## T1. Tệp bảng `definition/tables/<Nhóm>.tmdl` (đã quan sát)

```text
table 'Calculation group'
	lineageTag: <guid>

	calculationGroup

		calculationItem 'Calculation item' = SELECTEDMEASURE()

	column 'Calculation group column'
		dataType: string
		lineageTag: <guid>
		summarizeBy: none
		sourceColumn: Name
		sortByColumn: Ordinal

		annotation SummarizationSetBy = Automatic

	column Ordinal
		dataType: int64
		formatString: 0
		lineageTag: <guid>
		summarizeBy: sum
		sourceColumn: Ordinal

		annotation SummarizationSetBy = Automatic

	partition 'Calculation group' = calculationGroup
		mode: import

```

- **`precedence`**: bằng 0 thì không ghi. Khác 0 thì ghi `\t\tprecedence: N` ngay dưới dòng `\tcalculationGroup`, trước dòng trống (`calcgroup-steps/06-precedence`).
- **`ordinal`**: không bao giờ ghi, kể cả nhiều mục hay sau khi sắp lại. Thứ tự khối `calculationItem` là thứ tự mục (`03-item-reorder`).
- **Mục**: `\t\tcalculationItem <tên> = <biểu thức>`, rồi một dòng trống. Tên theo quy tắc trích dẫn TMDL (`'Calculation item'`, `Current`).
- **Chuỗi định dạng động**: sau dòng trống của mục, thêm `\t\t\tformatStringDefinition = <biểu thức>` và một dòng trống (`02-items`).
- **Đổi tên nhóm**: tên tệp, dòng `table` và tên partition đổi theo; `lineageTag` giữ nguyên. Tên cột nhóm là thuộc tính riêng, không tự đổi (`05-rename`, `07-group2`).
- **Xoá mục**: bỏ khối mục cùng dòng trống sau nó (`08-item-delete`).
- `[SUY ĐOÁN]` (buổi T001 không làm; theo quy tắc chung TMDL của measure và expression mà `TMDLWriter` đã khớp golden):
  - biểu thức nhiều dòng: `calculationItem <tên> =`, rồi mỗi dòng biểu thức sâu hơn dòng `calculationItem` hai mức (bốn tab);
  - mô tả: các dòng `\t\t/// …` ngay trên `calculationItem`.

## T2. `definition/model.tmdl`

- **`discourageImplicitMeasures`** là một dòng thuộc tính mô hình (`\tdiscourageImplicitMeasures`), đứng sau `defaultPowerBIDataSourceVersion` và trước `sourceQueryCulture`.
- **`annotation PBI_ProTooling = ["DevMode","CalcGroup"]`** nằm sau `PBI_QueryOrder`. Đây là chú thích mô hình bình thường: tạo nhóm đầu thì nối `"CalcGroup"` vào mảng sẵn có. Mô hình chưa có chú thích này thì tạo `["CalcGroup"]` (`[SUY ĐOÁN]`: mọi golden đều đã có `DevMode` vì lưu từ `.pbip`).
- **`ref table '<Nhóm>'`** nằm cuối danh sách `ref table`.
- **`PBI_QueryOrder`** không có tên bảng nhóm.
- **Nhóm thứ hai trở đi:** chỉ thêm `ref table`; chú thích và thuộc tính đã có thì không đổi, không hỏi implicit measures (`07-group2`).
- **Xoá nhóm cuối:** giữ nguyên cả `PBI_ProTooling` và `discourageImplicitMeasures` (`10-all-delete`).
- **Bỏ `discourageImplicitMeasures` khi còn nhóm:** Desktop không mở dự án ("DiscourageImplicitMeasures cannot be changed from true to false until all calculation groups in the model are deleted"). BI Pro áp TMDL như vậy thì ra issue, không đổi mô hình.

## T3. `.pbix` (`metadata.sqlitedb`), đã quan sát (`01`, `02`, `07`)

| Bảng | Dòng / cột |
|---|---|
| `CalculationGroup` | `ID`, `TableID`, `Precedence`, `Description` (rỗng), `ModifiedTime` |
| `CalculationItem` | `CalculationGroupID`, `Name`, `Expression`, `Ordinal` (0…n−1 theo thứ tự hiển thị), `FormatStringDefinitionID` (0 nếu không có), `State = 1`, `Description`, `ModifiedTime` |
| `FormatStringDefinition` | một dòng cho mỗi mục có chuỗi định dạng động: `ObjectID` = ID mục, `ObjectType = 47`, `Expression`, `State = 1` |
| `CalculationExpression` | không có dòng |
| `Table` | `CalculationGroupID` trỏ tới dòng `CalculationGroup` |
| `Partition` | `Type = 7`, `Mode = 0`, `DataView = 3`, `QueryDefinition` rỗng, `DataSourceID = 0`, `Name` = tên bảng |
| `Column` | `RowNumber` (Type 3, ẩn); cột nhóm: `ExplicitDataType 2`, `SummarizeBy 2`, `SourceColumn 'Name'`, `SortByColumnID` = `Ordinal`, không ẩn; `Ordinal`: `ExplicitDataType 6`, `SummarizeBy 3`, `FormatString '0'`, `SourceColumn 'Ordinal'`, không ẩn. Hai cột có chú thích `SummarizationSetBy = Automatic` |
| `Model` | `DiscourageImplicitMeasures = 1` |
| `Annotation` (ObjectType 1) | `PBI_ProTooling` như T2 |
| Lưu trữ | có dữ liệu VertiPaq: một dòng mỗi mục, xếp theo thứ tự tạo; cột `Ordinal` mang thứ tự hiển thị |

## T4. Thao tác (PBIXKit)

| Thao tác | `.pbix` | TMDL (qua `TMDLWriter` + gộp 023) |
|---|---|---|
| `.upsertCalculationGroup` (mới) | thêm bảng + T3; không `PBI_QueryOrder`; thêm `PBI_ProTooling` | tệp bảng mới T1; `model.tmdl` thêm `ref table`, chú thích |
| `.upsertCalculationGroup` (sửa) | giữ ID bảng và `LineageTag`; thay mục và dữ liệu | chỉ dòng của mục đổi |
| `.deleteCalculationGroup` | bỏ T3 và bảng | bỏ tệp bảng và `ref table`; xử lý chú thích theo T2 |
| `.setDiscourageImplicitMeasures` | `Model.DiscourageImplicitMeasures` | dòng thuộc tính T2 |
| `.convertLegacyCalculationGroups` | bảng sẵn có thành T3, bỏ khỏi `PBI_QueryOrder`, xoá `BIPro_CalculationGroups` | tệp bảng thành T1 |

## T5. Đọc

- `TMDLParser` đọc T1 thành `TMDLTable.calculationGroup`. `edits(old:new:)`:
  - định nghĩa khác → `.upsertCalculationGroup`;
  - bảng nhóm mất → `.deleteCalculationGroup`;
  - `discourageImplicitMeasures` đổi → `.setDiscourageImplicitMeasures`;
  - phần con không hiểu → issue `unrepresented`.
- `ModelMetadata(sqlite:)` đọc T3. Cột nhóm là cột có `SourceColumn = 'Name'`.
- Mở rồi lưu không sửa: 0 byte đổi.
