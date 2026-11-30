# Hợp đồng Swift Đợt 2 — K3 và K4

Chữ ký **đã chốt** sau lượt quan sát (W0) và phân tích tĩnh bằng REA (`rea@6.8.0`) trên Power BI Desktop `2.160.1151.0`. Chúng là đầu vào và đầu ra giữa engine, trạng thái editor và giao diện.

## Kết quả W0 ngày 2026-11-29

- Transpose sinh một bước `Transposed Table`. Count Rows sinh `Counted Rows` và trả scalar dù bảng có ô lỗi. Convert to List trên A hiện `Navigation` với biểu thức `Source[A]`. Binding dùng tên cột, ví dụ `T = Source[T]` trên PBIX đã mở lại. Tái dùng đường `drillDown(column:row: nil)` cho Convert to List. Ở bước giữa dùng hộp Navigation Step và thay các bước theo sau khi người dùng bấm Continue.
- Merge ở Transform lấy dấu phân cách bằng `Combiner.CombineTextByDelimiter` với `QuoteStyle.None`. Null vẫn chiếm vị trí khi ghép, còn ô lỗi cho Error. Hộp thoại gợi ý tên `Merged`. Ở Add Column, dùng `Text.Combine` trên danh sách giá trị theo thứ tự chọn và giữ cột nguồn. Null bị bỏ qua trong danh sách này.
- Parse XML dùng `Xml.Tables`, Parse JSON dùng `Json.Document`. Với Add Column, bỏ đối số kiểu và tạo tên duy nhất từ XML/JSON, ví dụ JSON.1 khi JSON đã có. Transform cho xử lý nhiều cột trong một bước. Bộ đọc XML phải giữ cấu trúc bảng con và tên cột mà `Xml.Tables` trả, gồm `Name`, `Table` và `Element:Text` trong fixture. JSON null trả null. XML null là lỗi ô.
- Ở K4-02, Statistics mở được ở Transform cho một cột số, còn ở Add Column thì mờ với cùng cột. Với hai cột N và Q, Add Column bật Statistics, tính trên từng dòng theo thứ tự các cột đã chọn. Count Distinct Values sinh `List.NonNullCount(List.Distinct({[N], [Q]}))`. Scientific trên một cột số chỉ có Base-10 và Natural cho logarithm.
- K4-02–06 dùng kết quả theo từng hàm M để kiểm giá trị biên. Ví dụ `/` và `Number.IntegerDivide` khác nhau khi mẫu số bằng 0. Cần xác nhận hàm và kiểu đầu ra Desktop sinh từ từng mục Ribbon trước khi chốt chữ ký.

[Bằng chứng, mã M và các mục còn mở](../phase-k-evidence/dot2/QUAN-SAT.md)

## K3 — bảng, cột, văn bản

Các kiểu và case bên dưới thuộc `Sources/MEngine/StepFactory.swift`. `StepCommand` giữ `Sendable, Equatable`. `ColumnOutput.replace` áp tại chỗ, `.add(name:)` giữ cột nguồn và dùng tên cột kết quả đã được kiểm tra.

```swift
public enum ColumnOutput: Sendable, Equatable {
    case replace
    case add(name: String)
}

public enum ColumnParseKind: Sendable, Equatable { case json, xml }

public enum SplitDelimiterPosition: Sendable, Equatable {
    case leftmost, rightmost, everyOccurrence
}
public enum SplitQuoteStyle: Sendable, Equatable { case none, csv }
public enum SplitTarget: Sendable, Equatable { case columns, rows }

// Bổ sung vào StepCommand
case transpose
case countRows
case detectType([ColumnTypeChange])
// Convert to List gọi case drillDown(column:row:) hiện có với row: nil.
case mergeColumns(columns: [String], separator: String, outputName: String,
                  nonTextColumns: [String] = [], keepSourceColumns: Bool = false)
case parse(columns: [String], kind: ColumnParseKind, output: ColumnOutput = .replace)
case addPrefix(column: String, prefix: String, output: ColumnOutput = .replace)
case addSuffix(column: String, suffix: String, output: ColumnOutput = .replace)

// Mở rộng splitByDelimiter, giữ mặc định của caller cũ
case splitByDelimiter(column: String, delimiter: String, into: [String],
                      position: SplitDelimiterPosition = .everyOccurrence,
                      quoteStyle: SplitQuoteStyle = .csv, target: SplitTarget = .columns)
// Index Custom gọi case addIndexColumn(start:step:) hiện có.

// Bổ sung vào GroupOperation
case allRows(sourceColumns: [MTypeFieldExpr])

// QueryEditorState+PhaseK.swift, @MainActor
extension QueryEditorState {
    public func detectedColumnTypes(columns: [String]) async -> [ColumnTypeChange]?
}
```

- `detectedColumnTypes` trả thay đổi theo thứ tự cột yêu cầu ở bước đang chọn. `nil` dành cho hủy hoặc không có bảng. Engine dùng `.detectType(changes)` để sinh `Table.TransformColumnTypes` chỉ cho cột được chọn, gồm cả cột được nhận lại là Any như Empty trong fixture. Giữ luồng xác nhận chèn bước ở giữa và cập nhật tham chiếu của bước kế tiếp. Danh sách rỗng biểu thị không có cột để sinh bước.
- `mergeColumns` nhận ít nhất hai cột theo thứ tự ghép. `keepSourceColumns: true` là Add Column. `separator: ""` biểu thị None. Với cột đầu vào không phải text, Transform bọc bảng bằng `Table.TransformColumnTypes(…, "en-US")` và Add Column bọc giá trị bằng `Text.From(…, "en-US")`. Editor cấp tên kết quả duy nhất theo so sánh không phân biệt hoa thường, ví dụ `q.1` khi `Q` đã có.
- `target: .columns` dùng `into` cho tên cột đầu ra. Hai đầu dùng `Splitter.SplitTextByEachDelimiter` với cờ hướng. `target: .rows` nhận `into: []`, giữ tên cột và dùng `Table.ExpandListColumn` với kiểu phần tử text mang metadata `Serialized.Text`. Cả hai dạng có bước `Changed Type` và một lần Undo cho cả lệnh. Với Columns cần cho nhập số cột. Khi để trống, tiếp tục kiểm cách Desktop chọn số cột từ preview có lỗi và preview sạch.
- `GroupAggregate(operation: .allRows(sourceColumns:), ...)` bỏ tham số `column`, kết quả là bảng lồng với kiểu bảng lấy từ schema bước đang chọn, gồm cả cột khoá. Dùng `expandColumn` hiện có để mở.
- Transpose, Count Rows, Detect Data Type, Convert to List và Split dùng đường Transform theo K3-01 đến K3-07; Merge Columns, Parse và Prefix/Suffix có đầu ra Add Column. Rename tiếp tục dùng `renameColumns(_:)`.

## K4 — số

```swift
public enum NumberStatistic: Sendable, Equatable {
    case sum, minimum, maximum, median, average, standardDeviation, count, countDistinct
}

public enum NumberArithmetic: Sendable, Equatable {
    case add, subtract, multiply, divide, integerDivide, modulo, percentage, percentOf
}

public enum NumberOperand: Sendable, Equatable {
    case constant(Double)
    case column(String)
}

public enum NumberUnaryOperation: Sendable, Equatable {
    // Scientific
    case absolute, power(NumberOperand), square, squareRoot, cube, exponent
    case naturalLogarithm, logarithmBase10, factorial
    // Trigonometry
    case sine, cosine, tangent, arcSine, arcCosine, arcTangent
    // Rounding
    case round(digits: Int), roundUp, roundDown
    // Information
    case isEven, isOdd, sign
}

// Bổ sung vào StepCommand
case numberStatistic(columns: [String], statistic: NumberStatistic, output: ColumnOutput = .replace)
case numberArithmetic(column: String, operation: NumberArithmetic, operands: [NumberOperand],
                      output: ColumnOutput = .replace)
case numberUnary(columns: [String], operation: NumberUnaryOperation, output: ColumnOutput = .replace)
```

`numberArithmetic` nhận toán hạng trái là `column`, sau đó là danh sách toán hạng có thứ tự. Giao diện truyền `.constant(value)` khi người dùng chọn Enter a value và `.column(name)` khi chọn Use values in a column ở Add Column. Xác nhận tập cột hợp lệ theo dữ liệu của bước hiện tại. Engine và giao diện đều kiểm số toán hạng theo phép (ví dụ phép cộng nhiều cột và phép chia hai toán hạng). Với hai cột số được chọn trong Add Column, Subtract dùng hai giá trị của dòng và Power dùng cột thứ hai làm số mũ. Transform Scientific có thể áp một hàm lên nhiều cột trong một bước. Thống kê ở Transform nhận một cột và trả scalar. Add Column dùng nhiều cột để tính từng dòng và giữ dữ liệu nguồn. Count Values gọi `List.NonNullCount` ở cả hai tab. Count Distinct Values gọi `List.NonNullCount(List.Distinct(…))`. Biểu thức Integer-Divide gán `Int64.Type`. Percentage dùng thứ tự `_ * hằng / 100`, Percent Of dùng `_ / hằng * 100`. Test giá trị biên theo probe Đợt 2, gồm chia số cho 0 và chia Duration cho 0.

## K4 — ngày, giờ, khoảng thời gian

```swift
public enum DateExtremum: Sendable, Equatable { case earliest, latest }
public enum TimeExtractKind: Sendable, Equatable { case timeOnly, localTime, parse, hour, startOfHour, endOfHour, minute, second }
public enum DurationScale: Sendable, Equatable { case multiply, divide }
public enum DurationStatistic: Sendable, Equatable { case sum, minimum, maximum, median, average }
public enum DurationExtractKind: Sendable, Equatable {
    case days, hours, minutes, seconds, totalYears, totalDays, totalHours, totalMinutes, totalSeconds
}

// Bổ sung vào DateExtractKind
case age, dateOnly, parse, daysInMonth
case startOfYear, endOfYear, startOfQuarter, endOfQuarter
case weekOfYear, weekOfMonth, startOfWeek, endOfWeek, dayOfWeek, dayOfYear
case startOfDay, endOfDay

// Giữ chữ ký extractDate hiện có và bổ sung các case vào StepCommand
case dateExtremum(column: String, kind: DateExtremum, output: ColumnOutput = .replace)
case extractTime(column: String, kind: TimeExtractKind, output: ColumnOutput = .replace)
case timeExtremum(column: String, kind: DateExtremum, output: ColumnOutput = .replace)
case extractDuration(column: String, kind: DurationExtractKind, output: ColumnOutput = .replace)
case scaleDuration(column: String, operation: DurationScale, factor: Double, output: ColumnOutput = .replace)
case durationStatistic(column: String, statistic: DurationStatistic)
```

Các chữ ký một cột bên trên dùng cho phép lấy thành phần. Trong các lựa chọn đã thử, Subtract và Combine Date and Time ở nhóm thời gian còn mờ. Chỉ bổ sung chữ ký khi có M sinh từ Desktop. Date và Time ▸ Parse trên text bọc `DateTimeZone.From` bên trong `Date.From` hoặc `Time.From`. Duration Total Years dùng `Duration.TotalDays(_) / 365`. Multiply và Divide dùng hằng số và kết quả có kiểu duration. Năm phép tổng hợp Duration ở Transform trả scalar. Trong các cặp cùng kiểu đã thử, cả ba nhóm ngày giờ mờ ở Add Column.

Trích xuất ngày tiếp tục dùng `extractDate(column:kind:newColumnName:)` với `nil` cho Transform. Mỗi ca thời gian giữ kiểu đã chọn trong preview. Dùng `changeType(_:culture:)`, `ColumnTypeChange` và `MColumnType.time/dateTimeZone/duration` hiện có. K4-01 đối chiếu kiểu nguồn M với kiểu mô hình quan sát trên PBIX mới của Desktop. Time dùng DateTime và Long Time. Duration dùng Double theo ngày. DateTimeZone dùng DateTime và General Date, lấy ngày giờ ghi trong giá trị và giữ offset ở lớp M. Chuyển đổi DateTimeZone sang giá trị ngày giờ ở ranh giới nạp mô hình. Preview và phép M tiếp tục nhận giá trị kèm offset. Khi nguồn không đọc được, bảng mô hình kiểu DateTime không đủ để tái dựng offset. Kiểm riêng trình bày preview fallback và tương thích PBIX cũ đã khai cột DateTimeZone là text.

Lệnh chưa cài trả `[]` từ `StepFactory.steps`; lý do hiển thị qua `StepCommandOutcome` hiện có. Khi tách thành nhiều bước, tác vụ xác nhận và Undo thực hiện cả lệnh một lần.
