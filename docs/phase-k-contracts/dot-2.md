# Hợp đồng Swift Đợt 2 — K3 và K4

Chữ ký **dự kiến**, chốt lại ở lượt quan sát (W0) của đợt. Chúng là đầu vào và đầu ra giữa engine, trạng thái editor và giao diện. Mã M, tên bước, giới hạn theo số cột và kiểu dữ liệu đối chiếu cùng lượt đó. Chưa cài mục nào.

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
case convertToList(column: String)
case mergeColumns(columns: [String], separator: String, outputName: String, keepSourceColumns: Bool = false)
case parse(column: String, kind: ColumnParseKind, output: ColumnOutput = .replace)
case addPrefix(column: String, prefix: String, output: ColumnOutput = .replace)
case addSuffix(column: String, suffix: String, output: ColumnOutput = .replace)

// Mở rộng case hiện có, giữ mặc định của caller cũ
case splitByDelimiter(column: String, delimiter: String, into: [String],
                      position: SplitDelimiterPosition = .everyOccurrence,
                      quoteStyle: SplitQuoteStyle = .csv, target: SplitTarget = .columns)
case addIndexColumn(start: Int, step: Int, name: String = "Index")

// Bổ sung vào GroupOperation
case allRows

// QueryEditorState+PhaseK.swift, @MainActor
extension QueryEditorState {
    public func detectedColumnTypes(columns: [String]) async -> [ColumnTypeChange]?
}
```

- `detectedColumnTypes` trả thay đổi theo thứ tự cột yêu cầu ở bước đang chọn. `nil` dành cho hủy hoặc không có bảng. Engine dùng `.detectType(changes)` để sinh `Table.TransformColumnTypes` từ kết quả dò. Danh sách rỗng biểu thị không có kiểu cần đổi.
- `mergeColumns` nhận ít nhất hai cột theo thứ tự ghép. `keepSourceColumns: true` là Add Column. `separator: ""` biểu thị None.
- `target: .columns` dùng `into` cho tên cột đầu ra. `target: .rows` nhận `into: []` và giữ tên cột nguồn.
- `GroupAggregate(operation: .allRows, ...)` bỏ tham số `column`, kết quả là bảng lồng. Dùng `expandColumn` hiện có để mở.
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
    case absolute, power(Double), square, squareRoot, cube, exponent
    case naturalLogarithm, logarithmBase10, logarithm(base: Double), factorial
    // Trigonometry
    case sine, cosine, tangent, arcSine, arcCosine, arcTangent
    // Rounding
    case round(digits: Int), roundUp(digits: Int), roundDown(digits: Int)
    // Information
    case isEven, isOdd, sign
}

// Bổ sung vào StepCommand
case numberStatistic(column: String, statistic: NumberStatistic, output: ColumnOutput = .replace)
case numberArithmetic(column: String, operation: NumberArithmetic, operands: [NumberOperand],
                      output: ColumnOutput = .replace)
case numberUnary(column: String, operation: NumberUnaryOperation, output: ColumnOutput = .replace)
```

`numberArithmetic` nhận toán hạng trái là `column`, sau đó là danh sách toán hạng có thứ tự. Giao diện truyền `.constant(value)` cho hộp nhập hằng, hoặc `.column(name)` cho các cột còn lại. Engine và giao diện đều kiểm số toán hạng theo phép (ví dụ phép cộng nhiều cột và phép chia hai toán hạng). Thống kê ở Transform có thể trả scalar. Add Column đặt kết quả theo ngữ cảnh truy vấn. Giá trị biên giữ lỗi ô theo probe Đợt 2.

## K4 — ngày, giờ, khoảng thời gian

```swift
public enum DateExtremum: Sendable, Equatable { case earliest, latest }
public enum TimeExtractKind: Sendable, Equatable { case timeOnly, hour, minute, second }
public enum DurationExtractKind: Sendable, Equatable {
    case days, hours, minutes, seconds, totalDays, totalHours, totalMinutes, totalSeconds
}

// Bổ sung vào DateExtractKind
case age, dateOnly
case startOfYear, endOfYear, startOfQuarter, endOfQuarter
case weekOfYear, weekOfMonth, startOfWeek, endOfWeek, dayOfWeek, dayOfYear
case startOfDay, endOfDay

// Giữ chữ ký extractDate hiện có và bổ sung các case vào StepCommand
case dateExtremum(column: String, kind: DateExtremum, output: ColumnOutput = .replace)
case extractTime(column: String, kind: TimeExtractKind, output: ColumnOutput = .replace)
case timeExtremum(column: String, kind: DateExtremum, output: ColumnOutput = .replace)
case extractDuration(column: String, kind: DurationExtractKind, output: ColumnOutput = .replace)
```

Trích xuất ngày tiếp tục dùng `extractDate(column:kind:newColumnName:)` với `nil` cho Transform. Mỗi ca thời gian giữ kiểu đã chọn trong preview. Dùng `changeType(_:culture:)`, `ColumnTypeChange` và `MColumnType.time/dateTimeZone/duration` hiện có. Việc ánh xạ sang định dạng lưu PBIX và round-trip thuộc K4-01.

Lệnh chưa cài trả `[]` từ `StepFactory.steps`; lý do hiển thị qua `StepCommandOutcome` hiện có. Khi tách thành nhiều bước, tác vụ xác nhận và Undo thực hiện cả lệnh một lần.
