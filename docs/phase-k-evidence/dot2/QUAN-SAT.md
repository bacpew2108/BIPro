# K3-W0 · Quan sát đợt 2

Ngày 2026-11-29, Windows 11, Power BI Desktop 2.160.1151.0, giao diện tiếng Anh. Hồ sơ K3-W0 trình duyệt. Các lệnh ở phần đầu được bấm ở bước cuối của một Blank Query trong báo cáo thử mới. Các lần thử dùng bước `Source` của [bảng 5 dòng, 8 cột](source.m).

## Các bước do Desktop sinh

| Lệnh ở Transform | Applied Steps | Biểu thức trên thanh công thức | Kết quả |
|---|---|---|---|
| Transpose | Transposed Table | `Table.Transpose(Source)` | 8 dòng, 5 cột Any tên Column1…Column5. Tên cột nguồn không đi vào dữ liệu. Null, ô lỗi và độ lệch múi giờ xuất hiện ở vị trí sau chuyển vị. [Ảnh](transpose.png) |
| Count Rows | Counted Rows | `Table.RowCount(Source)` | Preview chỉ hiện số 5, kể cả dòng chứa lỗi. [Ảnh](count-rows.png) |
| Convert to List, chọn A | Navigation | `Source[A]` | Nhãn bước và biểu thức đã hiện. Preview có dạng danh sách sau khi tải xong, xác nhận riêng trên PBIX đã mở lại. [Thanh công thức](convert-list.png) · [Preview danh sách](saved-list-preview.png) |
| Merge Columns, chọn A rồi Shift chọn B, dùng Comma | Merged Columns | `Table.CombineColumns(Source,{"A", "B"},Combiner.CombineTextByDelimiter(",", QuoteStyle.None),"Merged")` | Cột Merged thay A và B. Năm ô lần lượt là `a,b,c,X`, `,Y`, `,`, `"x,y",z,` và Error. Dấu phẩy có sẵn trong chuỗi được giữ nguyên. [Ảnh](merge-comma.png) |

Merge Columns mờ khi chỉ chọn cột A, bật khi chọn A và B. Hộp thoại mặc định Separator = `--None--`, New column name (optional) = `Merged`. Thứ tự trong danh sách là None, Colon, Comma, Equals Sign, Semicolon, Space, Tab, Custom. [Hộp thoại](merge-default.png) · [Danh sách](merge-separators.png)

### Convert to List trên PBIX đã lưu và mở lại

Bấm Convert to List trên cột T, trước thao tác chỉ có Source. Sau đó Applied Steps hiện Navigation và List Tools xuất hiện khi preview xong. Binding trong Advanced Editor là `T = Source[T]`. Danh sách có bốn ô theo thứ tự 1:00:00 PM, 12:00:00 AM, 11:59:59 PM và null. [Preview](saved-list-preview.png) · [Advanced Editor](saved-list-editor.png)

Ở giữa truy vấn, Convert to List mở hộp Navigation Step. Bấm Continue thay mọi bước phía sau Source bằng Navigation. Sau khi chạy, Applied Steps chỉ còn Source và Navigation với `Source[A]`. [Hộp xác nhận](convert-middle-confirm.png) · [Preview](convert-middle-list.png)

### Detect Data Type ở bước giữa

Truy vấn thử có hai bước và mười cột Any. Chọn DateText, trở lại Source rồi bấm Detect Data Type. Desktop mở Insert Step với hai nút Insert và Cancel. Chấp nhận tạo `Changed Type` bằng `Table.TransformColumnTypes(Source,{{"DateText", type date}})` trước Kept First Rows. M của bước sau trỏ tới Changed Type. [Dữ liệu](detect-types-source.m) · [Xác nhận chèn](detect-insert-confirm.png) · [Kết quả](detect-middle-result.png) · [M nguyên văn](detect-insert.m)

Chọn một dải bảy cột ở bước cuối rồi bấm Detect Data Type. Desktop sinh `Table.TransformColumnTypes(#"Kept First Rows",{{"Digits", Int64.Type}, {"DecimalText", type number}, {"DateText", type date}, {"BoolText", type logical}, {"Mixed", type text}, {"Empty", type any}, {"NumberValue", Int64.Type}})`. Chuỗi `001` thành số 1, cột trộn chữ và số thành text, cột toàn null vẫn là any. Chọn Digits rồi bấm Rename ở Transform mở ô sửa ngay tại tiêu đề. Chấp nhận tên `cqde` tạo bước `Renamed Columns`. [Dải cột](detect-selection.png) · [Kết quả dò](detect-multi.png) · [M dò](detect-multi.m) · [Sửa tiêu đề](rename-edit.png) · [M đổi tên](renamed.m)

### Merge Columns ở Add Column

Chọn B trước, giữ Ctrl chọn A, chọn Merge Columns rồi chọn Comma. Desktop giữ các cột nguồn, tạo bước `Inserted Merged Column` bằng `Table.AddColumn(Source, "Merged", each Text.Combine({[B], [A]}, ","), type text)`. Thứ tự trong M theo lần bấm B rồi A. Hàm `Text.Combine` bỏ qua phần tử null, nên dòng có B = "Y" và A = null cho "Y". [Hộp mặc định](merge-add-default.png) · [Bước và mã M](merge-add-comma.png) · [Probe hàm](probe-results.json)

Chọn B (Text) rồi N (Decimal Number) và mở menu chuột phải ở tiêu đề B. Merge Columns hiện sau Change Type và trước Group By. Chọn Custom, nhập dấu `x` và tên `q` trùng với cột `Q` sẵn có theo so sánh không phân biệt hoa thường. Desktop đặt `q.1` và dùng `Table.TransformColumnTypes(Source, {{"N", type text}}, "en-US")` bên trong `Table.CombineColumns`. Kết quả năm dòng là `Xx2.5`, `Yx-2.5`, `x0`, `x`, Error. [Menu](merge-mixed-context.png) · [Hộp Custom](merge-custom-default.png) · [Preview](merge-mixed-result.png) · [M nguyên văn](merge-mixed.m)

Cùng lựa chọn B rồi N ở Add Column, với Separator None, Desktop ghi `Table.AddColumn(Source, "Merged", each Text.Combine({[B], Text.From([N], "en-US")}, ""), type text)`. Chuyển kiểu nằm trong hàm tính từng dòng, giữ cột N kiểu ban đầu. [Hộp](merge-mixed-add-dialog.png) · [M](merge-mixed-add.png)

### Parse ở hai tab

Với cột văn bản A, cả hai menu đều có XML rồi JSON. Add Column thêm cột ở cuối với tên XML hoặc JSON. Desktop bỏ đối số kiểu kết quả ở cả hai lệnh Add Column. [Menu Transform](parse-transform-menu.png) · [Menu Add Column](parse-add-menu.png)

| Lệnh | Applied Steps | M sinh ra |
|---|---|---|
| [Transform ▸ XML](parse-xml-transform.png) | Parsed XML | `Table.TransformColumns(Source,{{"A", Xml.Tables}})` |
| [Transform ▸ JSON](parse-json-transform.png) | Parsed JSON | `Table.TransformColumns(Source,{{"A", Json.Document}})` |
| [Add Column ▸ XML](parse-xml-add.png) | Inserted Parsed XML | `Table.AddColumn(Source, "XML", each Xml.Tables([A]))` |
| [Add Column ▸ JSON](parse-json-add.png) | Inserted Parsed JSON | `Table.AddColumn(Source, "JSON", each Json.Document([A]))` |

Trên [fixture có dữ liệu hợp lệ và tên cột trùng](text-inputs.m), Transform chọn đồng thời A và B sinh `Table.TransformColumns(#"Kept First Rows",{{"A", Json.Document}, {"B", Json.Document}})`. Mỗi ô được phân tích riêng nên lỗi của B không chặn kết quả hợp lệ bên A. Add Column tự đặt `JSON.1` và `XML.1` vì JSON và XML đã có. [Parse hai cột](parse-multi-transform-json.png) · [JSON và tên trùng](parse-valid-json-add.png) · [XML và tên trùng](parse-valid-xml-add.png)

### Prefix, Suffix và Index Custom

Cả hai tab có bảy mục Format theo thứ tự lowercase, UPPERCASE, Capitalize Each Word, Trim, Clean, Add Prefix, Add Suffix. Hộp Prefix/Suffix mở với một ô Value rỗng. Nhập `pq` vào ô đó. [Menu Transform](format-transform-menu.png) · [Menu Add Column](format-add-menu.png) · [Hộp Prefix](prefix-dialog.png) · [Hộp Suffix](suffix-dialog.png)

| Lệnh | Applied Steps | M |
|---|---|---|
| [Transform ▸ Add Prefix](prefix-transform.png) | Added Prefix | `Table.TransformColumns(Source, {{"A", each "pq" & _, type text}})` |
| [Transform ▸ Add Suffix](suffix-transform.png) | Added Suffix | `Table.TransformColumns(Source, {{"A", each _ & "pq", type text}})` |
| [Add Column ▸ Add Prefix](prefix-add.png) | Inserted Prefix | `Table.AddColumn(Source, "Prefix", each "pq" & [A], type text)` |
| [Add Column ▸ Add Suffix](suffix-add.png) | Inserted Suffix | `Table.AddColumn(Source, "Suffix", each [A] & "pq", type text)` |

Index Column ▸ Custom mở hộp Add Index Column với hai ô trống Starting Index và Increment. Không có ô đặt tên cột. Nhập 5 và −2 sinh bước `Added Index` với `Table.AddIndexColumn(Source, "Index", 5, -2, Int64.Type)`. [Menu](index-menu.png) · [Mặc định](index-custom-dialog.png) · [Dữ liệu nhập](index-custom-inputs.png) · [Bước sinh ra](index-custom.png)

Starting Index có phần thập phân làm OK mờ. Starting Index = 1 và Increment = 0 hợp lệ, tạo `Table.AddIndexColumn(Source, "Index", 1, 0, Int64.Type)` và bốn giá trị Index đều bằng 1. [Từ chối số lẻ](index-fractional-disabled.png) · [Hộp với Increment 0](index-zero-dialog.png) · [Kết quả](index-zero-result.png)

Trên hai cột A và B cùng kiểu text, Transform ▸ Format mở được nhưng Add Prefix mờ. Menu Parse vẫn cho áp JSON lên cả hai cột. [Format lúc chọn hai cột](format-multi-menu.png) · [Parse lúc chọn hai cột](parse-multi-transform-menu.png)

### Split theo dấu và Group By ▸ All Rows

Split Column ▸ By Delimiter trên A mở với Comma, Each occurrence và dấu nháy kép. Danh sách dấu phân cách có Colon, Comma, Equals Sign, Semicolon, Space, Tab, Custom. Advanced options mặc định Columns và để trống số cột. Chọn Rows thì ô số cột biến mất. Quote Character có None và dấu nháy kép. [Lệnh](split-menu.png) · [Hộp mặc định](split-dialog.png) · [Dấu phân cách](split-delimiters.png) · [Advanced](split-advanced.png) · [Quote Character](split-quotes.png) · [Rows](split-rows-dialog.png)

| Chọn | M ở bước Split Column by Delimiter | Bước Changed Type |
|---|---|---|
| Left-most | `Table.SplitColumn` với `Splitter.SplitTextByEachDelimiter({","}, QuoteStyle.Csv, false)` và `{"A.1", "A.2"}` | Cả A.1 và A.2 thành text. Dòng `a,b,c` cho `a` và `b,c`. [M](split-left.m) · [Preview](split-left-result.png) |
| Right-most | Cùng hàm, đối số cuối của splitter là `true` | Cả hai cột thành text. Dòng `a,b,c` cho `a,b` và `c`. [M](split-right.m) · [Preview](split-right-result.png) |
| Columns, Each occurrence, số cột mặc định | `Table.SplitColumn` với `Splitter.SplitTextByDelimiter(",", QuoteStyle.Csv)` và `{"A.1", "A.2"}` trên fixture này | Hai cột text. Dòng `a,b,c` hiện `a` và `b`. Số cột mặc định không đạt số phần tối đa của fixture có lỗi. [M](split-every.m) · [Preview](split-every-result.png) |
| Columns, Each occurrence, số cột nhập 3 | Cùng splitter, đầu ra `{"A.1", "A.2", "A.3"}` | Ba cột text. Giữ đủ `a`, `b`, `c` trên dòng đầu. [Hộp](split-fixed-count-dialog.png) · [M](split-fixed-count.m) · [Preview](split-fixed-count-result.png) |
| Rows, Each occurrence | `Table.ExpandListColumn` trên kết quả `Table.TransformColumns`, với `Splitter.SplitTextByDelimiter(",", QuoteStyle.Csv)` và kiểu danh sách được gắn `Serialized.Text` | A thành text. Kết quả 8 dòng, gồm 3 dòng từ `a,b,c`, 2 từ chuỗi có dấu nháy, và mỗi null, chuỗi rỗng, lỗi vẫn chiếm một dòng. [M nguyên văn](split-rows.m) · [Advanced Editor](split-rows-editor.png) · [Preview](split-rows-result.png) |

Với cột chứa JSON, hộp gợi ý Custom và dấu `{`. Bật Split using special characters cho chọn Tab, Carriage Return, Line Feed, Carriage Return and Line Feed, Non-breaking Space. Chèn Tab và chọn Quote Character None sinh `Splitter.SplitTextByDelimiter("{#(tab)", QuoteStyle.None)`. [Gợi ý mặc định](split-suggested-custom.png) · [Menu ký tự](split-special-menu.png) · [Giá trị nhập](split-special-input.png) · [M nguyên văn](split-special.m) · [Kết quả](split-special-result.png)

Group By trên B mở ở Basic, tên cột `Count`, phép Count Rows. Đổi Operation sang All Rows giữ tên đã điền và cột đầu vào vẫn mờ. Bước `Grouped Rows` ghi `Table.Group(Source, {"B"}, {{"Count", each _, type table […]}})`. Phần kiểu bảng liệt kê đủ tám cột của Source. Kết quả có nhóm X, Y, null, chuỗi rỗng và Z, mỗi nhóm mang một bảng con. [Hộp mặc định](group-default.png) · [Phép tổng hợp](group-operations.png) · [All Rows](group-all-rows-dialog.png) · [M nguyên văn](group-all-rows.m) · [Preview](group-all-rows.png)

Nút mở rộng trên cột Count mặc định chọn Expand, chọn đủ tám cột và bật Use original column name as prefix. OK tạo `Expanded Count` bằng `Table.ExpandTableColumn(#"Grouped Rows", "Count", …)` và đặt tên Count.A…Count.Z. Giữ được cả khoá B ở bảng ngoài và Count.B ở bảng con. [Menu](group-expand-menu.png) · [Kết quả](group-expand-result.png) · [M nguyên văn](group-expanded.m)

## Ribbon số với một cột Decimal Number

Khi chọn riêng N ở Transform, cả sáu menu dưới đây mở được. Các mục trong bảng theo đúng thứ tự hiển thị. Khi chuyển sang Add Column và giữ nguyên N, Statistics chuyển sang màu xám, các nhóm Standard và Scientific vẫn bật. [Add Column với một cột số](add-one-number.png)

| Menu | Mục |
|---|---|
| [Statistics](stats-transform.png) | Sum, Minimum, Maximum, Median, Average, Standard Deviation, Count Values, Count Distinct Values |
| [Standard](standard-transform.png) | Add, Multiply, Subtract, Divide, Integer-Divide, Modulo, Percentage, Percent Of |
| [Scientific](scientific-transform.png) | Absolute Value, Square Root, Square, Cube, Power…, Exponent, Base-10, Natural, Factorial |
| [Trigonometry](trigonometry-transform.png) | Sine, Cosine, Tangent, Arcsine, Arccosine, Arctangent |
| [Rounding](rounding-transform.png) | Round Up, Round Down, Round… |
| [Information](information-transform.png) | Is Even, Is Odd, Sign |

### Transform ▸ Standard và nhập hằng

Các hộp Add, Percentage và Percent Of có Value trống lúc mở. Kết quả dưới đây dùng giá trị nhập 2.

| Mục | Applied Steps | M |
|---|---|---|
| Add [Hộp](standard-add-transform-dialog.png) · [Kết quả](standard-add-transform.png) | Added to Column | `Table.TransformColumns(Source, {{"N", each _ + 2, type number}})` |
| Percentage [Hộp](standard-percent-transform-dialog.png) · [Kết quả](standard-percent-transform.png) | Calculated Percentage | `Table.TransformColumns(Source, {{"N", each _ * 2 / 100, type number}})` |
| Percent Of [Hộp](standard-percent-of-transform-dialog.png) · [Kết quả](standard-percent-of-transform.png) | Calculated Percent Of | `Table.TransformColumns(Source, {{"N", each _ / 2 * 100, type number}})` |

Multiply, Subtract, Divide và Integer-Divide cũng dùng hộp Value. Với hằng 2, các bước sinh mã dưới đây, trong `Table.TransformColumns(Source, {{"N", each …, kiểu}})`.

| Mục | Applied Steps | Biểu thức | Kiểu |
|---|---|---|---|
| [Multiply](number-transform-multiply.png) | Multiplied Column | `_ * 2` | type number |
| [Subtract](number-transform-subtract.png) | Subtracted from Column | `_ - 2` | type number |
| [Divide](number-transform-divide.png) | Divided Column | `_ / 2` | type number |
| [Integer-Divide](number-transform-integer-divide.png) | Integer-Divided Column | `Number.IntegerDivide(_, 2)` | Int64.Type |
| [Modulo](number-transform-modulo.png) | Calculated Modulo | `Number.Mod(_, 2)` | type number |

### Add Column ▸ Standard

Hộp Add mặc định Enter a value, Value trống, OK mờ. Chuyển sang Use values in a column đổi ô nhập thành danh sách cột. Với N là cột chính, Desktop chọn Q trong hộp thử. OK tạo `Inserted Addition` bằng `Table.AddColumn(Source, "Addition", each [N] + [Q], type number)`. [Chọn phương thức](standard-add-operand-mode.png) · [Chọn cột](standard-add-column-input.png) · [Kết quả](standard-add-column-result.png)

Các phép dưới đây dùng hằng 2 ở Add Column. Biểu thức trong bảng là thân `each` của `Table.AddColumn(Source, "<tên>", each …, <kiểu>)`.

| Mục | Applied Steps | Tên cột | Biểu thức | Kiểu |
|---|---|---|---|---|
| [Add](number-add-add.png) | Inserted Addition | Addition | `[N] + 2` | type number |
| [Multiply](number-add-multiply.png) | Inserted Multiplication | Multiplication | `[N] * 2` | type number |
| [Subtract](number-add-subtract.png) | Inserted Subtraction | Subtraction | `[N] - 2` | type number |
| [Divide](number-add-divide.png) | Inserted Division | Division | `[N] / 2` | type number |
| [Integer-Divide](number-add-integer-divide.png) | Inserted Integer-Division | Integer-Division | `Number.IntegerDivide([N], 2)` | Int64.Type |
| [Modulo](number-add-modulo.png) | Inserted Modulo | Modulo | `Number.Mod([N], 2)` | type number |
| [Percentage](number-add-percentage.png) | Inserted Percentage | Percentage | `[N] * 2 / 100` | type number |
| [Percent Of](number-add-percent-of.png) | Inserted Percent Of | Percent Of | `[N] / 2 * 100` | type number |

Chọn cả N và Q. Transform làm mờ Statistics và Standard. Scientific vẫn có thể áp Abs trên cả hai cột trong một `Table.TransformColumns`. Add Column bật Standard, đổi nhãn Integer-Divide thành Divide (Integer) và làm mờ Percentage. Bấm Subtract chạy trực tiếp với `each [N] - [Q]`. Menu Scientific của Add Column với hai cột chỉ bật Power…. Bấm Power… chạy ngay, tạo `Inserted Power` và `Table.AddColumn(Source, "Power", each Number.Power([N], [Q]), type number)`. [Transform](transform-two-numbers.png) · [Abs hai cột](scientific-multi-abs.png) · [Standard hai cột](standard-add-two-menu.png) · [Subtract](standard-two-subtract.png) · [Scientific hai cột](scientific-two-add-menu.png) · [M Power hai cột](scientific-two-add-power.png)

### Power và Round

Power… mở hộp Power với ô Power trống. Nhập 2 tạo bước `Calculated Power` và `Table.TransformColumns(Source,{{"N", each Number.Power(_, 2), type number}})`. Round… mở hộp Round với ô Decimal Places trống. Nhập 2 tạo bước `Rounded Off` và `Table.TransformColumns(Source,{{"N", each Number.Round(_, 2), type number}})`. [Hộp Power](scientific-power-transform-dialog.png) · [M Power](scientific-power-transform.png) · [Hộp Round](rounding-round-transform-dialog.png) · [M Round](rounding-round-transform.png)

Ở Add Column, Power với hằng 2 tạo `Inserted Power` và `Table.AddColumn(Source, "Power", each Number.Power([N], 2), type number)`. Round nhận cả `-1` cho Decimal Places, tạo `Inserted Rounding` với `Table.AddColumn(Source, "Round", each Number.Round([N], -1), type number)`. [Power](number-add-power-constant.png) · [Input Round](number-add-round-negative-input.png) · [M Round](number-add-round.png)

Round Up và Round Down chạy trực tiếp. Bước Rounded Up hoặc Rounded Down dùng `Number.RoundUp` hoặc `Number.RoundDown` không truyền số chữ số và đổi cột sang `Int64.Type`. [Round Up](number-transform-round-up.png) · [Round Down](number-transform-round-down.png) · [Add Round Up](number-add-round-up.png) · [Add Round Down](number-add-round-down.png)

### Scientific

Ngoài Power…, các mục sau chạy trực tiếp. M có khung `Table.TransformColumns(Source,{{"N", <hàm>, type number}})`.

| Mục | Applied Steps ở Transform | Hàm | Add Column |
|---|---|---|---|
| [Absolute Value](number-transform-absolute.png) | Calculated Absolute Value | `Number.Abs` | [M](number-add-absolute.png) |
| [Square Root](number-transform-sqrt.png) | Calculated Square Root | `Number.Sqrt` | [M](number-add-sqrt.png) |
| [Square](number-transform-square.png) | Calculated Square | `each Number.Power(_, 2)` | [M](number-add-square.png) |
| [Cube](number-transform-cube.png) | Calculated Cube | `each Number.Power(_, 3)` | [M](number-add-cube.png) |
| [Exponent](number-transform-exponent.png) | Calculated Exponent | `Number.Exp` | [M](number-add-exponent.png) |
| [Base-10](number-transform-log10.png) | Calculated Base 10 Logarithm | `Number.Log10` | [M](number-add-log10.png) |
| [Natural](number-transform-ln.png) | Calculated Natural Logarithm | `Number.Ln` | [M](number-add-ln.png) |
| [Factorial](number-transform-factorial.png) | Calculated Factorial | `Number.Factorial` | [M](number-add-factorial.png) |

Add Column sinh bước Inserted với tên phép. Cột Base-10 Logarithm giữ dấu gạch nối trong tên cột.

### Trigonometry

Sáu mục đều thay cột N bằng `Table.TransformColumns(Source,{{"N", <hàm>, type number}})`. Bước là Calculated cộng tên phép.

| Mục | Hàm | Add Column |
|---|---|---|
| [Sine](number-transform-sin.png) | `Number.Sin` | [M](number-add-sin.png) |
| [Cosine](number-transform-cos.png) | `Number.Cos` | [M](number-add-cos.png) |
| [Tangent](number-transform-tan.png) | `Number.Tan` | [M](number-add-tan.png) |
| [Arcsine](number-transform-asin.png) | `Number.Asin` | [M](number-add-asin.png) |
| [Arccosine](number-transform-acos.png) | `Number.Acos` | [M](number-add-acos.png) |
| [Arctangent](number-transform-atan.png) | `Number.Atan` | [M](number-add-atan.png) |

Ở Add Column, dùng `Table.AddColumn(Source, "<tên phép>", each <hàm>([N]), type number)`. Tên bước bắt đầu bằng Inserted.

### Information

Is Even và Is Odd tạo `Checked Is Even` và `Checked Is Odd`, áp `Number.IsEven` hoặc `Number.IsOdd` trên N với kiểu logical. Sign tạo `Extracted Sign`, áp `Number.Sign` với `Int64.Type`. [Is Even](number-transform-is-even.png) · [Is Odd](number-transform-is-odd.png) · [Sign](number-transform-sign.png)

Add Column tạo cột và bước có tiền tố Inserted. Cả ba phép giữ kiểu kết quả như Transform. [Is Even](number-add-is-even.png) · [Is Odd](number-add-is-odd.png) · [Sign](number-add-sign.png)

### Transform ▸ Statistics

Khi N là cột duy nhất được chọn, Desktop thay preview bảng bằng kết quả scalar. Dòng cuối của N chứa lỗi. Cả hai lệnh đếm dùng `List.NonNullCount` và trên N đều hiện `Expression.Error: upstream`. `List.Count` trong probe đếm cả ô lỗi.

| Mục | Applied Steps | M |
|---|---|---|
| [Sum](stat-transform-sum.png) | Calculated Sum | `List.Sum(Source[N])` |
| [Minimum](stat-transform-minimum.png) | Calculated Minimum | `List.Min(Source[N])` |
| [Maximum](stat-transform-maximum.png) | Calculated Maximum | `List.Max(Source[N])` |
| [Median](stat-transform-median.png) | Calculated Median | `List.Median(Source[N])` |
| [Average](stat-transform-average.png) | Calculated Average | `List.Average(Source[N])` |
| [Standard Deviation](stat-transform-standard-deviation.png) | Calculated Standard Deviation | `List.StandardDeviation(Source[N])` |
| [Count Values](stat-transform-count-values.png) | Calculated Count | `List.NonNullCount(Source[N])` |
| [Count Distinct Values](stat-transform-count-distinct.png) | Calculated Distinct Count | `List.NonNullCount(List.Distinct(Source[N]))` |

### Add Column ▸ Statistics

Đã chọn đồng thời N và Q bằng Ctrl-bấm trong máy ảo. Statistics bật và mở đủ tám mục như Transform. Với Count Values, một lượt bấm thực tế lấy cả A, B, N, Q, kết quả bên dưới ghi theo đúng thanh công thức. [Hai cột đang chọn](add-two-numbers.png) · [Menu](stats-add.png)

| Mục | Applied Steps | Cột mới | Biểu thức cho từng dòng | Kiểu |
|---|---|---|---|---|
| [Sum](stat-add-sum.png) | Inserted Sum | Addition | `List.Sum({[N], [Q]})` | type number |
| [Minimum](stat-add-min.png) | Inserted Minimum | Minimum | `List.Min({[N], [Q]})` | type number |
| [Maximum](stat-add-max.png) | Inserted Maximum | Maximum | `List.Max({[N], [Q]})` | type number |
| [Median](stat-add-median.png) | Inserted Median | Median | `List.Median({[N], [Q]})` | type number |
| [Average](stat-add-average.png) | Inserted Average | Average | `List.Average({[N], [Q]})` | type number |
| [Standard Deviation](stat-add-sd.png) | Inserted Standard Deviation | Standard Deviation | `List.StandardDeviation({[N], [Q]})` | type number |
| [Count Values](stat-add-count.png) | Inserted Count | Count | `List.NonNullCount({[A], [B], [N], [Q]})` | Int64.Type |
| [Count Distinct Values](stats-count-distinct-add.png) | Inserted Distinct Count | Distinct Count | `List.NonNullCount(List.Distinct({[N], [Q]}))` | Int64.Type |

Desktop sinh `Table.AddColumn(Source, "Distinct Count", each List.NonNullCount(List.Distinct({[N], [Q]})), Int64.Type)`. Kết quả lần lượt là 2, 2, 1, 1 và Error. Ở hai dòng chỉ có một số, null bị loại khỏi phép đếm.

## Menu Date, Time và Duration

- **Date trên D.** Cả hai tab có Age, Date Only, Parse, Year, Start of Year, End of Year, Month, Start of Month, End of Month, Days in Month, Name of Month, Quarter of Year, Start of Quarter, End of Quarter, Week of Year, Week of Month, Start of Week, End of Week, Day, Day of Week, Day of Year, Start of Day, End of Day, Name of Day, Combine Date and Time, Earliest và Latest. Add Column có thêm Subtract Days. Với riêng D, Parse và Combine Date and Time mờ ở cả hai tab. Subtract Days và hai cực trị mờ ở Add Column. [Transform](date-transform-menu.png) · [Add Column](date-add-menu.png)
- **Time trên T.** Cả hai tab có Time Only, Local Time, Parse, Hour, Start of Hour, End of Hour, Minute, Second, Combine Date and Time, Earliest và Latest. Add Column có thêm Subtract. Với riêng T, Time Only và các phép lấy thành phần giờ bật. Local Time, Parse, Combine Date and Time mờ. Earliest và Latest bật ở Transform, mờ ở Add Column cùng với Subtract. [Transform](time-transform-menu.png) · [Add Column](time-add-menu.png)
- **Duration trên Span.** Cả hai tab có Days, Hours, Minutes, Seconds, Total Years, Total Days, Total Hours, Total Minutes, Total Seconds, Multiply, Divide, Sum, Minimum, Maximum, Median, Average. Add Column có thêm Subtract. Với riêng Span, Multiply và Divide bật ở cả hai tab. Add Column để mờ Subtract và năm phép tổng hợp. [Transform](duration-transform-menu.png) · [Add Column](duration-add-menu.png)

| Lệnh | Applied Steps | M |
|---|---|---|
| [Transform ▸ Date ▸ Age](date-age-transform.png) | Calculated Age | `Table.TransformColumns(Source,{{"D", each Date.From(DateTime.LocalNow()) - _, type duration}})` |
| [Transform ▸ Date ▸ Age trên DateTime](date-datetime-age.png) | Calculated Age | `Table.TransformColumns(Source,{{"When", each DateTime.LocalNow() - _, type duration}})` |
| [Transform ▸ Date ▸ Age trên DateTimeZone](date-zone-age-transform.png) | Calculated Age | `Table.TransformColumns(Source,{{"Z", each DateTimeZone.LocalNow() - _, type duration}})` |
| [Transform ▸ Time ▸ Local Time trên DateTimeZone](time-zone-local-transform.png) | Calculated Local Time | `Table.TransformColumns(Source,{{"Z", DateTimeZone.ToLocal, type datetimezone}})` |
| [Transform ▸ Date ▸ Earliest](date-earliest-transform.png) | Calculated Earliest | `List.Min(Source[D])` |
| [Transform ▸ Date ▸ Day of Week](date-weekday-transform.png) | Calculated Day of Week | `Table.TransformColumns(Source,{{"D", Date.DayOfWeek, Int64.Type}})` |
| [Transform ▸ Date ▸ Date Only trên cột Date](d-transform-only.png) | Extracted Date | `Table.TransformColumns(Source,{})` |
| [Add Column ▸ Date ▸ Date Only trên cột Date](d-add-only.png) | Inserted Date | `Table.AddColumn(Source, "Date", each DateTime.Date([D]), type date)` |
| [Transform ▸ Date ▸ Days in Month](date-days-in-month-transform.png) | Calculated Days in Month | `Table.TransformColumns(Source,{{"D", Date.DaysInMonth, Int64.Type}})` |
| [Transform ▸ Time ▸ Start of Hour](time-start-hour-transform.png) | Calculated Start of Hour | `Table.TransformColumns(Source,{{"T", Time.StartOfHour, type time}})` |
| [Transform ▸ Time ▸ Second](time-second-transform.png) | Extracted Second | `Table.TransformColumns(Source,{{"T", Time.Second, type number}})` |
| [Transform ▸ Time ▸ Earliest](time-earliest-transform.png) | Calculated Earliest | `List.Min(Source[T])` |
| [Transform ▸ Duration ▸ Seconds](duration-second-transform.png) | Extracted Seconds | `Table.TransformColumns(Source,{{"Span", Duration.Seconds, type number}})` |
| [Transform ▸ Duration ▸ Total Years](duration-years-transform.png) | Calculated Total Years | `Table.TransformColumns(Source,{{"Span", each Duration.TotalDays(_) / 365, type number}})` |


Các mục Date dưới đây được bấm trên D ở Transform. Tên bước là Calculated cộng tên mục và biểu thức có dạng `Table.TransformColumns(Source,{{"D", <hàm>, <kiểu>}})`. Latest có bước `Calculated Latest` và trả scalar bằng `List.Max(Source[D])`. [M Latest](d-transform-latest.png)

| Mục | Hàm | Kiểu kết quả | Add Column |
|---|---|---|---|
| [Start of Year](d-transform-start-year.png) | `Date.StartOfYear` | `type date` | [M](d-add-start-year.png) |
| [End of Year](d-transform-end-year.png) | `Date.EndOfYear` | `type date` | [M](d-add-end-year.png) |
| [Start of Quarter](d-transform-start-quarter.png) | `Date.StartOfQuarter` | `type date` | [M](d-add-start-quarter.png) |
| [End of Quarter](d-transform-end-quarter.png) | `Date.EndOfQuarter` | `type date` | [M](d-add-end-quarter.png) |
| [Week of Year](d-transform-week-year.png) | `Date.WeekOfYear` | `Int64.Type` | [M](d-add-week-year.png) |
| [Week of Month](d-transform-week-month.png) | `Date.WeekOfMonth` | `Int64.Type` | [M](d-add-week-month.png) |
| [Start of Week](d-transform-start-week.png) | `Date.StartOfWeek` | `type date` | [M](d-add-start-week.png) |
| [End of Week](d-transform-end-week.png) | `Date.EndOfWeek` | `type date` | [M](d-add-end-week.png) |
| [Day of Year](d-transform-day-year.png) | `Date.DayOfYear` | `Int64.Type` | [M](d-add-day-year.png) |
| [Start of Day](d-transform-start-day.png) | `Date.StartOfDay` | `type date` | [M](d-add-start-day.png) |
| [End of Day](d-transform-end-day.png) | `Date.EndOfDay` | `type date` | [M](d-add-end-day.png) |

Các ca Add Column trong cột cuối dùng `Table.AddColumn(Source, "<tên mục>", each <hàm>([D]), <kiểu>)`, tên bước Inserted cộng tên mục.


Với cột đã có kiểu Time, Time Only ở Transform tạo `Extracted Time` với `Table.TransformColumns(Source,{})`. Add Column tạo `Inserted Time` với `Table.AddColumn(Source, "Time", each DateTime.Time([T]), type time)`. Latest ở Transform tạo `Calculated Latest` với `List.Max(Source[T])`. [Transform Time Only](t-transform-only.png) · [Add Column Time Only](t-add-only.png) · [Latest](t-transform-latest.png)


| Thành phần Time | Transform | Add Column | Kiểu kết quả |
|---|---|---|---|
| Hour | [Extracted Hour](t-transform-hour.png) | [Inserted Hour](t-add-hour.png) | Int64.Type |
| Start of Hour | [Calculated Start of Hour](time-start-hour-transform.png) | [Inserted Start of Hour](t-add-start-hour.png) | type time |
| End of Hour | [Calculated End of Hour](t-transform-end-hour.png) | [Inserted End of Hour](t-add-end-hour.png) | type time |
| Minute | [Extracted Minute](t-transform-minute.png) | [Inserted Minute](t-add-minute.png) | Int64.Type |
| Second | [Extracted Second](time-second-transform.png) | [Inserted Second](time-second-add.png) | type number |

Trong năm dòng Time ở bảng trên, Transform dùng trực tiếp hàm `Time.<phép>` trong `Table.TransformColumns`. Add Column dùng `each Time.<phép>([T])` trong `Table.AddColumn`. Second dùng kiểu số vì giữ phần lẻ.


| Thành phần Duration | Transform | Add Column | Kiểu kết quả |
|---|---|---|---|
| Days | [M](span-transform-days.png) | [M](span-add-days.png) | Int64.Type |
| Hours | [M](span-transform-hours.png) | [M](span-add-hours.png) | Int64.Type |
| Minutes | [M](span-transform-minutes.png) | [M](span-add-minutes.png) | Int64.Type |
| Seconds | [M](span-transform-seconds.png) | [M](span-add-seconds.png) | type number |
| Total Days | [M](span-transform-total-days.png) | [M](span-add-total-days.png) | type number |
| Total Hours | [M](span-transform-total-hours.png) | [M](span-add-total-hours.png) | type number |
| Total Minutes | [M](span-transform-total-minutes.png) | [M](span-add-total-minutes.png) | type number |
| Total Seconds | [M](span-transform-total-seconds.png) | [M](span-add-total-seconds.png) | type number |

Các phép Duration trên gọi trực tiếp hàm `Duration.<tên>`. Tên bước bắt đầu bằng Extracted cho Days, Hours, Minutes, Seconds và Calculated cho các tổng.


Add Column đặt tên bước Inserted và tên cột theo nhãn phép, dùng thân `each Duration.<tên>([Span])`.

Duration Multiply và Divide mở hộp Value ở hai tab. Trong Transform, bước `Multiplied Column` hoặc `Divided Column` dùng `each _ * 2` hoặc `each _ / 2` với kiểu duration. Trong Add Column, `Inserted Multiplication` tạo `Multiplication` bằng `each [Span] * 2`. Chia 0 tạo `Inserted Division`, cột `Division`, `each [Span] / 0` và lỗi ô với giá trị số hữu hạn của Duration. [Multiply Transform](duration-multiply-transform.png) · [Divide Transform](duration-divide-transform.png) · [Multiply Add Column](duration-multiply-add.png) · [Divide Add Column](duration-divide-add-zero.png)

Duration ▸ Transform trả scalar cho [Sum](span-transform-sum.png), [Minimum](span-transform-min.png), [Maximum](span-transform-max.png), [Median](span-transform-median.png) và [Average](span-transform-average.png). Các bước có tiền tố Calculated, gọi lần lượt `List.Sum`, `List.Min`, `List.Max`, `List.Median` và `List.Average` trên `Source[Span]`.

Date ▸ Parse và Time ▸ Parse bật khi chọn cột text. Transform tạo `Parsed Date` hoặc `Parsed Time`, dùng `each Date.From(DateTimeZone.From(_))` hoặc `each Time.From(DateTimeZone.From(_))`. Add Column dùng cột tên Parse và thay `_` bằng trường của dòng. [Date Transform](date-parse-text.png) · [Time Transform](time-parse-text.png) · [Date Add Column](date-parse-text-add.png) · [Time Add Column](time-parse-text-add.png)

Khi chọn đồng thời D (Date) và T (Time) ở Add Column, cả Date và Time mờ. Với fixture có hai cột cùng kiểu, các menu Date, Time, Duration cũng mờ khi chọn từng cặp tương ứng. [Khác kiểu](date-time-two-add-ribbon.png) · [Fixture](temporal-pairs-source.m) · [Hai Date](date-two-add-ribbon.png) · [Hai Time](time-two-add-ribbon.png) · [Hai Duration](span-two-add-ribbon.png)

## Kiểu thời gian trong PBIX đã lưu

Đã lấy lại 12 cặp giá trị từ hai bản dump của bảng Goc trong lần đối chiếu PBIX đợt 1. Cả bốn giá trị Clock và cả bốn giá trị Span khớp trước/sau refresh, gồm null, Duration −0,5 ngày và Duration 0,5 giây. Ba giá trị Zoned có dữ liệu đổi từ chuỗi ISO sang chuỗi ngày giờ en-US, giữ độ lệch +07:00, +00:00 và −05:30. Zoned null giữ nguyên. Đây là dữ liệu đo ở đợt 1 trên PBIX do BI Pro ghi. Đợt này đã đo riêng kiểu và format string Desktop chọn khi nạp một truy vấn mới. [Giá trị từng ô](pbix-refresh.tsv) · [Cách đo lần gốc](../dot1/lead/desktop/QUAN-SAT.md)


Trong báo cáo mới do chính Desktop tạo, dùng bảng bốn dòng trong fixture và bấm Apply changes. Metadata mô hình cho Time là DateTime với format `Long Time`, Duration là Double tính theo ngày và không có format string riêng, DateTimeZone là DateTime với format `General Date`. Cột Z vẫn có độ lệch ở Power Query. Mô hình nhận ngày giờ ghi trong giá trị. Ví dụ `2025-01-02 03:04:05 +07:00` và `2025-01-02 03:04:05 +00:00` cho cùng một ngày giờ `2025-01-02 03:04:05`. Giá trị Time `13:00:00.125` thành `1899-12-30 13:00:00.1266670` khi đọc từ mô hình. Lưu báo cáo thành PBIX, mở lại một bản sao và refresh Query1. Tất cả 12 ô mục tiêu và cả ba trường kiểu/định dạng khớp trước và sau refresh. [M nguồn](model-types-source.m) · [Preview](model-types-preview.png) · [Metadata và giá trị](model-types-roundtrip.json)

## Kết quả chạy M trên Desktop

[Probe tự đủ dữ liệu](probe.m) tạo bảng gồm Operation, Sample, Result. Trong báo cáo thử trên máy ảo, tạo một bảng tạm với partition M là nội dung probe, refresh bảng bằng engine của Desktop, đọc bảng kết quả bằng DAX rồi xoá bảng tạm. Để chạy lại trong giao diện, dán probe vào Advanced Editor của Blank Query. Probe cố định `en-US` khi chuyển kết quả thành chữ. Với ngày giờ, chuỗi hiển thị có thể lược phần giây lẻ. Với bảng lồng, Result ghi cả tên cột. Một lỗi khi duyệt cả bảng hoặc dòng có thể chặn việc biểu diễn các ô còn lại của bảng hoặc dòng đó.

Có 408 cặp Operation/Sample khác nhau, thuộc 84 biểu thức thử. Nhóm số có 150 cặp, danh sách 50, ngày 78, giờ 16, khoảng thời gian 40, văn bản 54, bảng 20. M trong probe do người kiểm viết. Chỉ bảng ở mục trên xác nhận M sinh từ lệnh giao diện trong lượt này. [Kết quả gốc](probe-results.json)

| Đầu vào | Kết quả quan sát |
|---|---|
| Chia cho 0 | `2.5 / 0` → ∞, `-2.5 / 0` → −∞, `0 / 0` → NaN. `Number.IntegerDivide(_, 0)` cho NaN ở cả ba số. |
| Làm tròn và modulo | `Number.Round(2.5, 0)` → 2, với −2.5 → −2. `Number.Mod(-2.5, 2)` → −0.5. |
| Danh sách | `List.StandardDeviation({2, null, -2, 2})` → 2.3094010767585034, danh sách một số → 0, rỗng → null. `List.Count({1, error "upstream"})` → 2, còn `List.NonNullCount` truyền lỗi. |
| Ngày, giờ, khoảng thời gian | `Date.StartOfWeek(#date(2024,12,31))` → 2024-12-29. `Time.Second(#time(23,59,58.125))` → 58.125. Với `-#duration(1,2,3,4.5)`, Seconds → −4.5 và TotalHours → −26.05125. |
| Parse | Với null, `Json.Document` trả null còn `Xml.Tables` báo lỗi kiểu. Với cùng XML mẫu, `Xml.Tables` và `Xml.Document` trả schema bảng khác nhau. Ribbon dùng `Xml.Tables` ở cả hai tab. |
| Ghép hai cột | Với null và `"y"`, `Combiner.CombineTextByDelimiter(",", QuoteStyle.None)` trong Transform cho `",y"`. Biểu thức thử `Text.Combine({[A], [B]}, ",")` cho `"y"`. Ở Add Column, Desktop dùng `Text.Combine` như phép thử. |

Probe bổ sung trả 70 dòng kết quả. Split thành dòng với metadata `Serialized.Text` tạo ba dòng cho `a,b,c`, một dòng null và một dòng chứa chuỗi rỗng. Phép chia Duration cho 0 cho lỗi phạm vi Duration. Split CSV giữ cụm chữ có dấu phẩy nằm trong dấu nháy. [M](probe-extra.m) · [Kết quả](probe-extra-results.json)

## Các điểm chưa xác nhận và đề xuất triển khai

- Subtract Days, Time/Duration Subtract và Combine Date and Time hiện mờ trong các lựa chọn đã thử. Chưa tái hiện được đầu vào mở khoá. Đề xuất giữ mờ những mục này cho tới khi có M sinh từ Desktop. Các phép lấy thành phần, Parse, Age, cực trị và phép Duration đã có đủ ví dụ theo điểm vào ghi ở trên.
- Chưa chốt thuật toán chọn số cột khi để trống trong Split by Delimiter. Hai cột là kết quả trên fixture có lỗi dù có dòng tách được ba phần. Ưu tiên số cột do người dùng nhập khi có. Quy tắc đề xuất cho ô trống và các mẫu bổ sung cần chốt trong K3-05.
- Preview ở cuối truy vấn đã đo trên PBIX mở lại. Hộp Insert Step và Navigation Step đã tái hiện với Detect Data Type và Convert to List. Các lệnh còn lại dùng luồng xác nhận chung của BI Pro và cần test trước khi qua cổng đợt 2.
- Replace Values trên hai kiểu số khác nhau có ghi nhận từ đợt 1 về kiểu trong hộp thoại. Kiểu của từng cột sau lệnh sẽ kiểm riêng trong K4-02. [Ghi nhận V-8 đợt 1](../dot1/lead/desktop/QUAN-SAT-UI.md)

Thao tác Ctrl-bấm dùng mã phím 37 trong máy ảo. Các frame đen từng xuất hiện trong `prlctl capture`. Khi gặp lại, lượt cuối chụp riêng cửa sổ Windows 11 với cùng vùng crop.

## Bổ sung phân tích tĩnh bằng REA (`rea@6.8.0`)

Ngày 2026-11-29, phân tích tĩnh trực tiếp các assembly Power BI Desktop `2.160.1151.0` (`C:\Program Files\WindowsApps\Microsoft.MicrosoftPowerBIDesktop_2.160.1151.0_x64__8wekyb3d8bbwe\bin`) bằng `rea inspect-managed-artifact` và `rea inspect-managed-members`:

| Tệp nguồn | REA Evidence ID | Nội dung chốt |
|---|---|---|
| `Microsoft.Mashup.Document.dll` | `ev_c138cb5e62f91836`, `ev_64cd1fd44ff4acea`, `ev_a8019ff233f67b2b`, `ev_05239cdb8c60a66f`, `ev_05a6ecac88786357` | `SplitColumnByDelimiterFormula`, `SplitColumnFormula`, `DelimiterDetector`, `CombineColumnsFormula`, `InsertMergedColumnFormula`, `MergeDateAndTimeFormula`, `InsertMergedDateTimeFormula`, `AutoTypeDetector`, `EngineTextTypeDetector`, `NumberTransformFormula`, `NumberPowerFormula`, `NumberRoundFormula`, `AddIndexColumnFormula`, `TransposeFormula`, `RowCountFormula`, `JsonDocument`, `XmlTables`, `ReplaceItemsFormula`, `Modules.Library.*` |
| `Microsoft.Mashup.Client.UI.dll` | `ev_fde805a49984d75b`, `ev_3ed24ed1ec927209`, `ev_0c76d03453171aec` | `SplitColumnByDelimiterBuilder` (`InferDelimiter`, `GetNumberOfColumnsInput`, `GetQuoteStyleDropdown`, `GetSpecialCharactersCheckbox`, `GetSplitByRadioGroup`, `GetSplitToRadioGroup`), `ReplaceValuesBuilder` |
| `Microsoft.MashupEngine.dll` | `ev_527806eb03942411` | Xác nhận định danh assembly engine |

Các điểm mở ở mục trên được chốt từ bằng chứng REA:

1. **Số cột mặc định của Split by Delimiter khi bỏ trống (`SplitColumnByDelimiterFormula`, `ev_a8019ff233f67b2b`):** Desktop ước lượng bằng công thức `List.Max({List.Max(List.Transform(List.FirstN(Prev[Col], N), each List.Count(Splitter.SplitTextByDelimiter(delim)(Text.From(_, culture))))), minCols})`. Nếu gặp ô lỗi trong mẫu quét, biểu thức thất bại và rơi về mặc định `2` cột — giải thích chính xác lý do fixture có lỗi ở W0 chỉ sinh `{"A.1", "A.2"}` dù dòng đầu có 3 phần. Trên preview sạch, số cột bằng `max(số phần tối đa trên mẫu, 2)`.
2. **Split to Rows (`SplitColumnFormula`, `ev_05a6ecac88786357`):** chuỗi kiểu danh sách nguyên văn là `let itemType = (type nullable text) meta [Serialized.Text = true] in type {itemType}`, theo sau bởi `Table.ExpandListColumn` và bước `Changed Type` đổi cột tách sang `type text`.
3. **Standard nhiều cột ở Add Column (`AddFormulaModule`, `MultiplyFormulaModule`, `ev_05a6ecac88786357`):** khi chọn từ 2 cột số trở lên, `Add` sinh `List.Sum({[C1], [C2], ...})` và `Multiply` sinh `List.Product({[C1], [C2], ...})`; với đúng 2 cột, `Subtract` sinh `[C1] - [C2]`, `Divide` sinh `[C1] / [C2]`, `Divide (Integer)` sinh `Number.IntegerDivide([C1], [C2])` (`Int64.Type`), `Modulo` sinh `Number.Mod([C1], [C2])`, `Percent Of` sinh `[C1] / [C2] * 100`, `Power` sinh `Number.Power([C1], [C2])`.
4. **Combine Date and Time & Subtract ngày/giờ (`MergeDateAndTimeFormulaBase`, `SubtractFormulaModule`, `ev_a8019ff233f67b2b`):** Desktop dùng `(columns) => List.First(columns) & List.Last(columns)` cho Combine Date and Time và `{0} - {1}` cho Subtract. Các mục này tiếp tục giữ mờ theo phạm vi W0 đã thống nhất khi chọn cột chưa phù hợp, và engine hỗ trợ toán tử `&` cho `date & time -> datetime` cùng `-` cho `dateTimeZone - dateTimeZone -> duration`.
5. **Replace Values trên nhiều cột số khác kiểu (`ReplaceItemsFormula`, `ev_05a6ecac88786357`):** sinh một bước `Table.ReplaceValue(Prev, old, new, Replacer.ReplaceValue, {"C1", "C2"})` giữ nguyên kiểu ban đầu của từng cột (`Int64` vẫn là `Int64`, `Decimal` vẫn là `Decimal`) khi giá trị thay thế tương thích.
