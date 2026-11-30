# K1-W0 · Quan sát đợt 3 (K1 + K5) bằng REA

Ngày 2026-11-29, Power BI Desktop `2.160.1151.0` (`C:\Program Files\WindowsApps\Microsoft.MicrosoftPowerBIDesktop_2.160.1151.0_x64__8wekyb3d8bbwe\bin`), phân tích tĩnh bằng **REA** (`rea-agents@6.8.0`: `inspect-managed-artifact`, `inspect-managed-members`) kèm đối chiếu JS nhúng (đã kiểm SHA-256 khớp manifest) và lược đồ `metadata.sqlitedb` của `.pbix` Desktop.

## Hồ sơ bằng chứng REA

| Tệp nguồn | SHA-256 (16 ký tự đầu) | REA Evidence ID | Phạm vi quan sát |
|---|---|---|---|
| `Microsoft.Mashup.Client.UI.dll` | — (5.068 resources) | `ev_0347c789a1d343a3` | JS hộp thoại: `addconditionalcolumnbuilder.js`, `querypropertiesdialog.js`, `querygrouppropertiesdialog.js`, `steppropertiesdialog.js`, `extractquerydialog.js`, `createfunctionquerydialog.js`, `createfunctionquerycontrol.js`, `insertcolumninvocationbuilder.js`, `appendtablesbuilder.js` |
| `Microsoft.Mashup.Client.Models.dll` | `8202128c15f06f32` | `ev_6e0310b2d03e8c7b` | `JsonExtractQueryResult`, `JsonFunctionParameter`, `JsonFunctionQueryBinding`, `JsonPropertiesDialogResult` |
| `Microsoft.Mashup.Client.Packaging.dll` | `dba33b71ac27e0b3` | `ev_10b12210e276dc22` | `QueryGroupMetadata` (`id`, `name`, `description`, `order`, `parentId`), `QueriesMetadataKey`, `QueryMetadataKey` (`QueryGroupId`, `IsFunctionQuery`, `LoadedAsTable`, `LoadAsTableDisabled`) |
| `Microsoft.Mashup.Document.dll` | `a1303318e4b829b6` | `ev_c15fa4a486cb8048`, `ev_82a7e2c911c56ebc`, `ev_f1bc184b6bb53e96` | `QueryGroup`, `Query`, `Queries`, `FormulaSyntax`, `AddConditionalColumnFormula`, `AddJoinColumnFormula`, `AppendTablesFormula`, `GenericInvokeFormula`, `FunctionQueryBinding` |
| `Microsoft.Mashup.DocumentServices.dll` | `e5c5a722fba67e09` | `ev_5fd08a09929f4bee` | `ByExample.TransformGenerators.*` (`TextCombine`, `TextPart`, `TextLength`, `TextReplace`, `TextSelectOrRemove`, `DateCombine`, `DateTimeCombine`, `NumberCombine`, `Reference`, `ColumnFiller`) |
| `Microsoft.MashupEngine.dll` | `4d4197e49695f96e` | `ev_017916867a564855` | `FuzzyMatching.*` (`FuzzyJoinOptions`, `FuzzyNestedJoinParameters`, `FuzzyNestedJoinFunctionValue`, `ExternalFuzzyMatcher`) |
| `Microsoft.DataIntegration.FuzzyMatching.dll` | — | `ev_1ee68ad4f3b8859a` | `JaccardComparer`, `FuzzyLookupEntry.FuzzyLookupParameters` (ngưỡng, không phân biệt hoa thường, gộp khoảng trắng) |
| `Microsoft.PowerBI.Client.Windows.dll` | `d6608ce05d09d060` | `ev_55c4e201c7836c3a` | `ModelingQueryGroupAdapter`, `QueryPropertiesDialog` (`isQueryLoadedToModelAsTable`) |

---

## K1-01 · Truy vấn (Blank, Delete, Duplicate, Reference, Order, Rename)

Quan sát từ `Microsoft.Mashup.Host.Document.Model.Query` & `Queries` (`ev_f1bc184b6bb53e96`):
- **Blank Query**: tên mặc định `Query1` (tăng số nếu trùng, không phân biệt hoa thường); biểu thức khởi tạo `let\n    Source = ""\nin\n    Source`.
- **Duplicate (`Query.Duplicate`)**: sao chép toàn bộ mã M và `QueryGroupId`, tên dạng `<Name> (2)`, `<Name> (3)`…
- **Reference (`Query.Reference`)**: tạo truy vấn mới trong cùng `QueryGroupId`, biểu thức `let\n    Source = <Ref>\nin\n    Source` (với `<Ref>` là `MQuery.reference(to: sourceName)`).
- **Delete (`Query.Delete`)**: kiểm tra mọi truy vấn khác tham chiếu tới tên truy vấn bị xoá (`GetContentReferences`); nếu còn truy vấn phụ thuộc thì từ chối và trả danh sách tên truy vấn đang dùng.
- **Order (`Queries.MoveQuery`, `PBI_QueryOrder`)**: thứ tự lưu trong `Annotation` mô hình (`ObjectType = 1, ObjectID = 1, Name = 'PBI_QueryOrder'`, mảng JSON tên truy vấn).
- **Rename (`Queries.OnQueryRenamed`)**: đổi tên truy vấn chưa nạp sửa trực tiếp `Expression` + mọi tham chiếu M của truy vấn phụ thuộc; truy vấn đã nạp dùng cơ chế Cascade Rename sẵn có để đổi tên bảng, DAX, PBIR và các tham chiếu M.

## K1-02 · Nhóm thư mục & Thuộc tính truy vấn (PBIX round-trip)

Quan sát từ `metadata.sqlitedb` của `.pbix` Desktop, `QueryGroup` (`ev_c15fa4a486cb8048`), `QueryGroupMetadata` (`ev_10b12210e276dc22`), `ModelingQueryGroupAdapter` (`ev_55c4e201c7836c3a`) và `querypropertiesdialog.js`:
- **Lược đồ SQLite `QueryGroup`**:
  ```sql
  CREATE TABLE [QueryGroup](
    [ID] INTEGER PRIMARY KEY,
    [ModelID] INTEGER,
    [Folder] TEXT,
    [Description] TEXT
  )
  ```
  - Nhóm con lưu đường dẫn phân cách bởi `\` trong `Folder` (ví dụ `Staging`, `Staging\Raw`).
  - Thứ tự nhóm: `Annotation` với `ObjectType = 42`, `ObjectID = QueryGroup.ID`, `Name = 'PBI_QueryGroupOrder'`, `Value = "<số thứ tự từ 0>"`.
- **Liên kết truy vấn ↔ nhóm & thuộc tính**:
  - Truy vấn bật **Enable load** (`Table` + `Partition`):
    - Mô tả: `[Table].Description`
    - Nhóm: `[Partition].QueryGroupID` (`0` hoặc `NULL` = gốc)
    - Include in report refresh: `[Table].ExcludeFromModelRefresh` (`0` = bật, `1` = tắt)
  - Truy vấn tắt **Enable load** (`Expression`, gồm cả hàm tuỳ chỉnh):
    - Mô tả: `[Expression].Description`
    - Nhóm: `[Expression].QueryGroupID` (`0` hoặc `NULL` = gốc)
- **Hành vi hộp Query Properties** (`querypropertiesdialog.js`, rộng 412 px):
  - Trường: `Name`, `Description`, `Enable load to report`, `Include in report refresh`.
  - Khi bỏ chọn `Enable load to report`: tự động bỏ chọn và làm mờ `Include in report refresh`, đồng thời hiện cảnh báo nếu bảng đang được nạp vào mô hình. Khi bật lại `Enable load to report`, mở lại `Include in report refresh` về giá trị cũ.
  - Xoá nhóm thư mục (`Queries.UngroupQueryGroup` / `DeleteQueryGroup`): giữ nguyên các truy vấn và đưa thành viên (cùng nhóm con) về nhóm cha (`parentID`).
- **Hộp Query Group Properties** (`querygrouppropertiesdialog.js`, rộng 412 px): `Name` và `Description`.

## K1-03 · Applied Steps (Delete Until End, Insert Step After, Extract Previous, Step Description)

Quan sát từ `Query` (`ev_f1bc184b6bb53e96`), `steppropertiesdialog.js` và `extractquerydialog.js`:
- **Delete Until End**: xoá từ bước đang chọn tới hết danh sách bước (`steps[index...]`), cập nhật `resultName` về bước liền trước (`steps[index - 1].name`). Không cho xoá nếu bước đầu tiên (`index == 0`) sẽ làm rỗng truy vấn.
- **Xoá bước giữa có bước sau phụ thuộc**: hỏi xác nhận trước khi xoá nếu bước phía sau tham chiếu trực tiếp tên bước bị xoá.
- **Insert Step After (`Query.InsertStepAfter`)**: chèn bước mới sau `index` với tên `Custom1` (tăng số nếu trùng) và biểu thức tham chiếu thẳng bước liền trước (`= <prevRef>`), nối lại bước kế tiếp vào bước mới; giao diện đặt tiêu điểm vào thanh công thức để sửa ngay.
- **Extract Previous (`Query.ExtractStepsAsNewQuery`, `extractquerydialog.js`)**:
  - Hộp thoại hỏi tên truy vấn mới (mờ trên bước 0 vì không có bước trước đó).
  - Tạo truy vấn mới chứa các bước `0..<index` với `resultName = steps[index - 1].name`, cùng `QueryGroupId`.
  - Truy vấn hiện tại thay `0..<index` bằng một bước `Source = <newQueryRef>`, bước từng đứng ở `index` đổi tham chiếu bước trước đó sang `Source`.
- **Step Description (`steppropertiesdialog.js`, `FormulaSyntax.FormatComment`)**:
  - Hộp Step Properties sửa đồng thời `Name` và `Description`.
  - Chú thích M gắn ngay trước dòng bước tương ứng trong `let … in`: hỗ trợ đọc/giữ nguyên cả `// …` và `/* … */` sẵn có; khi ghi mô tả mới dùng dòng `// …` trước bước (Desktop nhận diện là mô tả bước).

## K1-04 · Đọc ngược bước M thành `StepCommand` (Bánh răng)

Quan sát từ `Microsoft.Mashup.Host.Document.Formulas.*` (`ev_c15fa4a486cb8048`, `ev_82a7e2c911c56ebc`):
- Mỗi lớp `*Formula` trong Desktop đều có cặp `OnGetFormulaText` (sinh M) và `TryAccess` (đọc ngược AST thành trạng thái hộp thoại).
- `StepFactory.recognize(_:after:currentQuery:)` nhận danh sách bước M (hỗ trợ cả nhóm 2 bước như Split + Changed Type) và tên bước liền trước, trả về `StepCommand?`:
  - Khớp tròn `recognize(steps(for: c)) == c` cho mọi lệnh hộp thoại đã có trên `main` và đợt 3: `filterRows`, `excludeValues`, `removeEmpty`, `replaceValues`, `replaceErrors`, `splitByDelimiter`, `splitByCharacterCount`, `splitByPositions`, `splitByTransition`, `groupBy`, `pivot`, `unpivot`, `unpivotOther`, `unpivotOnlySelected`, `merge` (gồm fuzzy), `append`, `addCustomColumn`, `addIndexColumn`, `keepTopRows`, `keepBottomRows`, `keepRowRange`, `removeTopRows`, `removeBottomRows`, `removeAlternateRows`, `selectColumns`, `removeColumns`, `removeOtherColumns`, `reorderColumns`, `renameColumns`, `sort`, `changeType`, `changeTypeWithLocale`, `fillDown`, `fillUp`, `promoteHeaders`, `duplicateColumn`, `extractText`, `formatText`, `datePart`, `drillDown`, `conditionalColumn`, `invokeFunction`.
  - Dạng M viết tay không nhận ra trả `nil` → bấm bánh răng chuyển tiêu điểm sang thanh công thức.

## K5-01 · Conditional Column

Quan sát từ `AddConditionalColumnFormula` (`ev_c15fa4a486cb8048`) và `addconditionalcolumnbuilder.js`:
- **Tên bước**: `Added Conditional Column` (trùng thì đánh số `Added Conditional Column1`…).
- **Cú pháp M nguyên văn** (`OnGetFormulaText` → `Table.AddColumn` + `FormulaSyntax.FormatEach` + `FormulaSyntax.FormatIfThenElse`):
  ```m
  Table.AddColumn(Prev, "NewCol", each if [Col] = "A" then 1 else if [Col] > 10 then [Other] else null)
  ```
  - Không thêm đối số kiểu thứ 4 ở `Table.AddColumn` (giữ `type any` như Desktop).
  - Các toán tử (dùng chung bộ `FilterFormulaBase`):
    - `=`, `<>`, `>`, `>=`, `<`, `<=`
    - `Text.StartsWith([c], v)`, `not Text.StartsWith([c], v)`
    - `Text.EndsWith([c], v)`, `not Text.EndsWith([c], v)`
    - `Text.Contains([c], v)`, `not Text.Contains([c], v)`
  - Mỗi vế so sánh (`compareTo`), kết quả (`result`) và nhánh `else` (`otherwise`) chọn được giữa hằng số (`Enter a value`) hoặc cột (`Select a column`). Nhánh `else` bỏ trống sinh `null`.
  - Hộp thoại hỗ trợ thêm mệnh đề (`Add Clause`), xoá, di chuyển lên/xuống (`rowMoveUp`, `rowMoveDown`).

## K5-02 · Create Function & Invoke Custom Function

Quan sát từ `Queries.CreateFunctionQuery` (`ev_f1bc184b6bb53e96`), `createfunctionquerycontrol.js`, `insertcolumninvocationbuilder.js`, `GenericInvokeFormula`:
- **Create Function**:
  - Chuyển truy vấn mẫu thành hàm M dạng:
    ```m
    let
        Source = (param1 as any, param2 as any) => let
            ...
        in
            LastStep
    in
        Source
    ```
    (thay tham chiếu tới `sourceQuery` của từng tham số bằng tên tham số `param`).
  - Truy vấn hàm tự động tắt `enableLoad = false` (lưu vào bảng `Expression` trong PBIX, `PBI_ResultType = Function`), hiện biểu tượng `fx` trong khung Queries.
  - Nhận dạng hàm: `functionParameterNames(of:)` phân tích biểu thức hàm ở đỉnh truy vấn (`(p1, p2) => …` hoặc `let Source = (p1, p2) => … in Source`) trả danh sách tên tham số theo thứ tự khai báo.
- **Invoke Custom Function**:
  - **Tên bước**: `Invoked Custom Function`.
  - **Cú pháp M nguyên văn**:
    ```m
    Table.AddColumn(Prev, "NewCol", each MyFunc([Col1], "lit", OtherQuery))
    ```
  - Đối số từng tham số hỗ trợ: cột (`[Col]`), hằng số (`MLiteral`), hoặc tên truy vấn/tham số.
  - Đánh giá trên từng dòng: lỗi ở một dòng thành ô lỗi (`.error`), không làm sập cả bảng.

## K5-03 · Merge / Append as New & Fuzzy Matching

Quan sát từ `AddJoinColumnFormula`, `AppendTablesFormula` (`ev_82a7e2c911c56ebc`) và `Microsoft.DataIntegration.FuzzyMatching.dll` (`ev_1ee68ad4f3b8859a`):
- **Merge as New**: tên mặc định `Merge1`, `Merge2`…; biểu thức:
  ```m
  let
      Source = Table.NestedJoin(LeftQuery, {"K"}, RightQuery, {"K"}, "RightQuery", JoinKind.LeftOuter)
  in
      Source
  ```
- **Append as New**: tên mặc định `Append1`, `Append2`…; biểu thức:
  ```m
  let
      Source = Table.Combine({Q1, Q2, Q3})
  in
      Source
  ```
- **Fuzzy Merge (`Table.FuzzyNestedJoin`)**:
  - Mẫu nguyên văn từ `AddJoinColumnFormula` (`ev_82a7e2c911c56ebc`):
    ```m
    Table.FuzzyNestedJoin(Prev, {"K"}, RightQuery, {"K"}, "RightQuery", JoinKind.LeftOuter, [IgnoreCase=true, IgnoreSpace=true, Threshold=0.8])
    ```
  - Các khoá bản ghi tuỳ chọn chuẩn Desktop: `IgnoreCase` (mặc định `true`), `IgnoreSpace` (nhãn UI "Match by combining text parts", mặc định `true`), `Threshold` (mặc định `0.8`, phạm vi `0.0...1.0`), `NumberOfMatches` (tuỳ chọn), `TransformationTable` (tuỳ chọn).
  - **Thuật toán khớp mờ** (`JaccardComparer` + `FuzzyLookupParameters` trong `Microsoft.DataIntegration.FuzzyMatching.dll`):
    - Chuẩn hoá văn bản: nếu `IgnoreCase`, chuyển chữ thường theo Unicode; tách thành các từ (word tokens) và n-gram ký tự; nếu `IgnoreSpace`, so sánh thêm dạng bỏ khoảng trắng để ghép phần tách từ (ví dụ `"Power BI"` khớp `"PowerBI"`).
    - Tính điểm tương đồng Jaccard kết hợp độ tương đồng ký tự (Levenshtein chuẩn hoá) trong `[0.0, 1.0]`. Hai khoá khớp khi điểm `>= Threshold` (với nhiều cột khoá, trung bình/đồng thời đạt ngưỡng; `null` chỉ khớp khi cả hai cùng `null` ở exact, hoặc không khớp ở fuzzy).
    - **[SUY ĐOÁN phạm vi khớp]**: Desktop dùng thêm bảng trọng số TF-IDF/token cluster trên tập lớn (`TokenWeightProvider`, `GreedyTokenClusterProvider`); BI Pro cài bản xác định thuần Swift dùng Jaccard token + n-gram 3 ký tự + Levenshtein chuẩn hoá + chế độ bỏ khoảng trắng (`IgnoreSpace`), ghi rõ ranh giới trong tài liệu và test.

## K5-04 · Column From Examples

Quan sát từ `Microsoft.Mashup.DocumentServices.ByExample.TransformGenerators.*` (`ev_5fd08a09929f4bee`) và `columnbyexamplecontrol.js`:
- Hai lối vào ở tab **Add Column**: `From All Columns` và `From Selection`.
- Tập sinh biến đổi hữu hạn theo thứ tự ưu tiên từ đơn giản tới phức tạp:
  1. Tham chiếu trực tiếp cột (`[Col]`) và đổi kiểu chữ (`Text.Upper`, `Text.Lower`, `Text.Proper`, `Text.Trim`)
  2. Phần của ngày (`Date.Year`, `Date.Month`, `Date.MonthName`, `Date.Day`, `Date.DayOfWeekName`, `Date.QuarterOfYear`)
  3. Cắt đầu/cuối/khoảng cố định (`Text.Start`, `Text.End`, `Text.Range`)
  4. Tách theo dấu phân cách (`Text.BeforeDelimiter`, `Text.AfterDelimiter`, `Text.BetweenDelimiters`)
  5. Ghép cột và hằng số tiền tố/hậu tố/phân cách (`Text.Combine({…}, delim)` hoặc `&`)
- Quy tắc an toàn: kiểm tra ứng viên trên **mọi ví dụ người dùng nhập**; chỉ trả biểu thức M một dòng (đưa vào `addCustomColumn`) khi khớp 100% ví dụ và không mơ hồ; nếu không tìm thấy hoặc mơ hồ trả `nil` kèm thông báo rõ.
