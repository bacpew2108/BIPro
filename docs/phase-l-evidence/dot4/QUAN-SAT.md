# Quan sát REA — Phase L Đợt 4 (Modeling Nâng Cao & Refresh Tách Rời)

- **Nguồn trích xuất**: Power BI Desktop `2.160.1151.0` (`build/l-out/rea/Microsoft.PowerBI.Tabular.dll`, `Microsoft.PowerBI.Client.Windows.dll`, `Microsoft.PowerBI.Client.Shared.dll`)
- **Ngày quan sát**: 2026-11-30
- **Phạm vi**: L4-01 (`Data groups` / `Groups`), L4-02 (`New parameter`: Numeric range & Fields), L4-03 (`Calculation groups`), L4-04 (`Refresh ▾` Schema / Data).

---

## 1. Calculation Groups (TOM & TMDL — `Microsoft.PowerBI.Tabular.dll`, `Microsoft.PowerBI.Client.Windows.dll`)

- **Cấu trúc TOM xác nhận từ `Microsoft.PowerBI.Tabular.dll`**:
  - `CalculationGroup` (thuộc `Table`, liên kết 1-1 qua `CalculationGroupID` / `CalculationGroupID.Table`), gồm thuộc tính `Precedence` (`Int`, `SetCalculationGroupPrecedenceSchemaChange`).
  - `CalculationGroupPartitionSource` / `CalculationGroupSource`: phân vùng đặc biệt cho bảng Calculation Group.
  - `CalculationItem` (`CalculationItemCollection`, `CalculationItems`): mỗi mục có:
    - `Name: String`
    - `Expression: String` (biểu thức DAX sử dụng `SELECTEDMEASURE()`, `SELECTEDMEASURENAME()`, `ISSELECTEDMEASURE(...)`)
    - `Ordinal: Int` (`CalculationItem_Ordinal`, `SetCalculationItemOrdinalSchemaChange`)
    - `FormatStringDefinition` (`IFormatStringDefinition`, `FormatStringDefinitionID`): biểu thức DAX định dạng động cho chuỗi hiển thị (`FormatStringExpression`).
  - Bảng Calculation Group chứa 1 cột tên nhóm (`Column` hiển thị tên item, sắp xếp theo cột ẩn `Ordinal` kiểu `Int64`).
  - Trong TMDL:
    ```tmdl
    table 'Time Intelligence'
        calculationGroup
            precedence: 10
            calculationItem 'YTD' = CALCULATE(SELECTEDMEASURE(), DATESYTD('Date'[Date]))
                ordinal: 0
                formatStringDefinition = "#,##0"
    ```
  - Lưu trữ tương thích SQLite Metadata T2 trong `PBIXKit`:
    - `Table` đánh dấu bằng bảng `CalculationGroup` (`ID`, `TableID`, `Precedence`) & `CalculationItem` (`ID`, `CalculationGroupID`, `Name`, `Expression`, `Ordinal`, `FormatStringDefinitionID`) hoặc `Annotation` `BIPro_CalculationGroup` song song để bảo toàn round-trip và tương thích Desktop `2.160`.

## 2. Data Groups & Binning (`Data groups` / `Groups`)

- **Cơ chế Desktop**:
  - `GroupByColumn` (`GroupByColumns`, `SetGroupByColumnsSchemaChange`, `GroupingDesignState`): tạo một cột tính toán mới trên cùng bảng nguồn (`Table[Column (groups)]` hoặc `Table[Column (bins)]`).
  - **Chế độ List**: ánh xạ tập giá trị gốc vào tên nhóm bằng biểu thức `SWITCH(TRUE(), ...)`, tuỳ chọn nhóm phần còn lại vào `"Other"` (hoặc giữ nguyên giá trị gốc).
  - **Chế độ Bin (số / ngày)**: chia khoảng theo `binSize` (`FLOOR([Col] / size, 1) * size` hoặc `INT(([Col] - min) / size) * size + min`) hoặc theo `binCount` (`size = (max - min) / count`).
  - Cột sinh ra là cột tính toán bình thường nên hoạt động xuyên suốt trên mọi visual, slicer, filter, sort và lưu tròn trịa trong `.pbix` + TMDL.

## 3. New Parameter (Numeric Range & Fields Parameter — `CreateWhatIfParameter`, `ParameterMetadata`)

- **Numeric Range (What-if) Parameter** (`CreateWhatIfParameter`):
  - Sinh một bảng tính toán mới: `'<Name>' = GENERATESERIES(<min>, <max>, <increment>)` với cột `'<Name>'[Value]` (hoặc `'<Name>'[<Name>]`).
  - Sinh measure đi kèm: `'<Name> Value' = SELECTEDVALUE('<Name>'[<Name>], <defaultValue>)`.
  - Tuỳ chọn chèn ngay một `slicer` lên trang hiện tại gắn cột tham số.
- **Fields Parameter** (`ParameterMetadata`, `ConceptualParameterMetadata`, `ExtendedProperty` loại `JsonExtendedProperty`):
  - Sinh bảng tính toán với 3 cột:
    1. Tên hiển thị (`<Name>`, cột hiển thị trên slicer, `SortByColumn = <Name> Order`)
    2. Tham chiếu trường (`<Name> Fields`, giá trị `NAMEOF('Table'[Column])` hoặc `NAMEOF('Table'[Measure])`, mang `ExtendedProperty` `ParameterMetadata = {"version": 3, "kind": 2}` và `GroupByColumns`)
    3. Thứ tự (`<Name> Order`, `Int64`, `0, 1, 2, ...`).
  - Trên `VisualDataLoader`, khi một visual gắn cột Fields Parameter vào trục/giá trị, engine đọc giá trị đang được lọc từ bảng Fields Parameter, giải mã tham chiếu `NAMEOF('Table'[Field])` và thay thế động vào truy vấn của visual.

## 4. Refresh Tách Rời (`Schema` / `Data` — `Microsoft.PowerBI.Client.Windows.dll`)

- Các phương thức xác nhận trong `Microsoft.PowerBI.Client.Windows.dll`:
  - `GetQueriesToRefreshSchema`, `GetAllQueriesToRefreshSchema`, `get_CanRefreshSchema`
  - `GetAllQueriesToRefreshData`, `set_RefreshData`, `additionalTablesToRefreshData`
- **Hành vi**:
  - `RefreshScope.schemaAndData` (mặc định): cập nhật lược đồ cột từ truy vấn M + nạp lại toàn bộ dữ liệu hàng.
  - `RefreshScope.schemaOnly`: chạy truy vấn M lấy metadata/schema cột mới (thêm/xoá/đổi kiểu cột) nhưng giữ nguyên dữ liệu hiện có (hoặc sinh cột rỗng cho cột mới) mà không nạp lại hàng loạt dữ liệu nặng.
  - `RefreshScope.dataOnly`: nạp lại dữ liệu từ nguồn cho các bảng có nguồn M nhưng giữ nguyên cấu trúc lược đồ cột hiện tại của mô hình (không thêm/xoá cột mới phát sinh từ nguồn).
