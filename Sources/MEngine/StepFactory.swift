// Phase F, T055: lệnh Ribbon của Power Query Editor → bước M. Tên bước và biểu thức khớp nguyên văn Desktop 2.159
// (`docs/phase-f-evidence/vm-f3/QUAN-SAT.md` mục 1, golden `chuoi-1.m`, `chuoi-2.m`). Lệnh chưa quan sát ghi [SUY ĐOÁN] bên dưới.

import Foundation
import ColumnStore

public enum MLiteral: Sendable, Equatable {
    case null
    case logical(Bool)
    case number(Double)
    case text(String)
    case date(Double)
    case dateTime(Double)
    case time(Double)
    case duration(Double)
    case dateTimeZone(Double, offsetMinutes: Int)
    case parameter(String)

    public init?(_ value: StoredValue, sourceType: MSourceType?) {
        switch (sourceType, value) {
        case (.time, .dateTime(let serial)):
            guard Self.validDateSerial(serial) else { return nil }
            self = .time(ColumnTypeFormats.normalizedSeconds(in: serial - floor(serial)))
        case (.duration, .double(let days)):
            guard ColumnTypeFormats.validDuration(days) else { return nil }
            self = .duration(ColumnTypeFormats.normalizedSeconds(in: days))
        case (.dateTimeZone, .string(let text)):
            guard case .dateTimeZone(let serial, let offset)? = ColumnTypeFormats.zone(text) else { return nil }
            self = .dateTimeZone(serial, offsetMinutes: offset)
        default:
            self.init(value, dateOnly: sourceType == .date)
        }
    }

    public init?(_ value: StoredValue, dateOnly: Bool = false) {
        switch value {
        case .blank: self = .null
        case .integer(let number): self = .number(Double(number))
        case .double(let number) where number.isFinite: self = .number(number)
        case .currency(let scaled): self = .number(Double(scaled) / 10_000)
        case .string(let text): self = .text(text)
        case .boolean(let value): self = .logical(value)
        case .dateTime(let serial) where Self.validDateSerial(serial):
            self = dateOnly ? .date(serial) : .dateTime(serial)
        default: return nil
        }
    }

    var m: String {
        switch self {
        case .null: "null"
        case .logical(let b): b ? "true" : "false"
        case .number(let d): d == d.rounded() && abs(d) < 1e15 ? String(Int64(d)) : String(d)
        case .text(let s): StepFactory.quote(s)
        case .date(let serial): Self.dateExpression(serial)
        case .dateTime(let serial): Self.dateTimeExpression(serial)
        case .time(let serial): Self.timeExpression(serial)
        case .duration(let days): Self.durationExpression(days)
        case .dateTimeZone(let serial, let offset): Self.dateTimeZoneExpression(serial, offset: offset)
        case .parameter(let name): MQuery.reference(to: name)
        }
    }

    private static func dateExpression(_ serial: Double) -> String {
        guard validDateSerial(serial) else { return "error \"Invalid date\"" }
        let civil = ValueDateHelper.civilFromSerial(floor(serial))
        return "#date(\(civil.year), \(civil.month), \(civil.day))"
    }

    private static func dateTimeExpression(_ serial: Double) -> String {
        guard validDateSerial(serial) else { return "error \"Invalid date or time\"" }
        let day = floor(serial)
        let elapsed = (serial - day) * 86_400
        let hours = Int(elapsed / 3600)
        let minutes = Int(elapsed / 60) % 60
        let seconds = elapsed - Double(hours * 3600 + minutes * 60)
        let civil = ValueDateHelper.civilFromSerial(day)
        return "#datetime(\(civil.year), \(civil.month), \(civil.day), \(hours), \(minutes), \(MLiteral.number(seconds).m))"
    }

    private static func timeExpression(_ serial: Double) -> String {
        guard (0..<1).contains(serial) else { return "error \"Invalid time\"" }
        let (hours, minutes, seconds) = clockParts(serial, after: 0)
        return "#time(\(hours), \(minutes), \(MLiteral.number(seconds).m))"
    }

    private static func durationExpression(_ days: Double) -> String {
        guard ColumnTypeFormats.validDuration(days) else { return "error \"Invalid duration\"" }
        let magnitude = abs(days)
        let wholeDays = floor(magnitude)
        let (hours, minutes, seconds) = clockParts(magnitude, after: wholeDays)
        let sign = days < 0 ? -1 : 1
        return "#duration(\(sign * Int(wholeDays)), \(sign * hours), \(sign * minutes), \(MLiteral.number(Double(sign) * seconds).m))"
    }

    private static func dateTimeZoneExpression(_ serial: Double, offset: Int) -> String {
        guard validDateSerial(serial), (-840...840).contains(offset) else { return "error \"Invalid datetimezone\"" }
        let day = floor(serial)
        let civil = ValueDateHelper.civilFromSerial(day)
        let (hours, minutes, seconds) = clockParts(serial, after: day)
        return "#datetimezone(\(civil.year), \(civil.month), \(civil.day), \(hours), \(minutes), \(MLiteral.number(seconds).m), \(offset / 60), \(offset % 60))"
    }

    private static func clockParts(_ serial: Double, after day: Double) -> (Int, Int, Double) {
        let elapsed = (serial - day) * ColumnTypeFormats.secondsPerDay
        let rounded = elapsed.rounded()
        // Bỏ nhiễu dấu phẩy động nếu giây nguyên vẫn dựng lại đúng serial.
        let seconds = rounded < ColumnTypeFormats.secondsPerDay && day + rounded / ColumnTypeFormats.secondsPerDay == serial
            ? rounded
            : elapsed
        let wholeSeconds = Int(seconds)
        let hours = wholeSeconds / 3600
        let minutes = wholeSeconds / 60 % 60
        return (hours, minutes, seconds - Double(hours * 3600 + minutes * 60))
    }

    private static func validDateSerial(_ serial: Double) -> Bool {
        serial >= -693_593 && serial < 2_958_466
    }
}

public struct SortKey: Sendable, Equatable {
    public var column: String
    public var descending: Bool
    public init(column: String, descending: Bool) { self.column = column; self.descending = descending }
}

public struct ColumnRename: Sendable, Equatable {
    public var old: String
    public var new: String
    public init(old: String, new: String) { self.old = old; self.new = new }
}

public struct ErrorReplacement: Sendable, Equatable {
    public var column: String
    public var value: MLiteral
    public init(column: String, value: MLiteral) { self.column = column; self.value = value }
}

/// Kiểu cột của lệnh Data Type (Desktop, VM-F3 và Phase K W0).
public enum MColumnType: Sendable, Hashable {
    case text, wholeNumber, decimal, fixedDecimal, percentage, date, dateTime, dateTimeZone, time, duration, logical, binary, any

    var m: String {
        switch self {
        case .text: "type text"
        case .wholeNumber: "Int64.Type"
        case .decimal: "type number"
        case .fixedDecimal: "Currency.Type"
        case .percentage: "Percentage.Type"
        case .date: "type date"
        case .dateTime: "type datetime"
        case .dateTimeZone: "type datetimezone"
        case .time: "type time"
        case .duration: "type duration"
        case .logical: "type logical"
        case .binary: "type binary"
        case .any: "type any"
        }
    }
}

public struct ColumnTypeChange: Sendable, Equatable {
    public var column: String
    public var type: MColumnType
    public init(column: String, type: MColumnType) { self.column = column; self.type = type }
}

/// Lệnh Format (tab Transform và Add Column).
public enum TextFormat: Sendable, Equatable {
    case lowercase, uppercase, capitalizeEachWord, trim, clean

    var stepName: String {
        switch self {
        case .lowercase: "Lowercased Text"
        case .uppercase: "Uppercased Text"
        case .capitalizeEachWord: "Capitalized Each Word"
        case .trim: "Trimmed Text"
        case .clean: "Cleaned Text"
        }
    }

    public var defaultColumnName: String {
        switch self {
        case .lowercase: "lowercase"
        case .uppercase: "UPPERCASE"
        case .capitalizeEachWord: "Capitalize Each Word"
        case .trim: "Trim"
        case .clean: "Clean"
        }
    }

    var addStepName: String {
        switch self {
        case .lowercase: "Inserted Lowercase"
        case .uppercase: "Inserted Uppercase"
        case .capitalizeEachWord: "Inserted Capitalized Each Word"
        case .trim: "Inserted Trimmed Text"
        case .clean: "Inserted Cleaned Text"
        }
    }

    var function: String {
        switch self {
        case .lowercase: "Text.Lower"
        case .uppercase: "Text.Upper"
        case .capitalizeEachWord: "Text.Proper"
        case .trim: "Text.Trim"
        case .clean: "Text.Clean"
        }
    }
}

/// Kiểu join của hộp Merge Queries. Tên hằng M theo tài liệu (`JoinKind.*`).
public enum JoinChoice: String, Sendable, Equatable, CaseIterable {
    case leftOuter = "JoinKind.LeftOuter", rightOuter = "JoinKind.RightOuter", fullOuter = "JoinKind.FullOuter"
    case inner = "JoinKind.Inner", leftAnti = "JoinKind.LeftAnti", rightAnti = "JoinKind.RightAnti"
}

/// Phép tổng hợp của Group By.
public enum GroupOperation: Sendable, Equatable, Hashable {
    case sum, average, median, min, max, countRows, countDistinctRows
    case allRows(sourceColumns: [MTypeFieldExpr])
}

public enum PivotAggregation: String, CaseIterable, Sendable {
    case noAggregation
    case countAll = "List.Count"
    case countNonNull = "List.NonNullCount"
    case minimum = "List.Min"
    case maximum = "List.Max"
    case median = "List.Median"
    case sum = "List.Sum"
    case average = "List.Average"
}

public enum TextSplitTransition: Sendable, Equatable {
    case lowercaseToUppercase, uppercaseToLowercase, digitToNonDigit, nonDigitToDigit

    var stepName: String {
        switch self {
        case .lowercaseToUppercase: "Split Column by Lowercase to Uppercase"
        case .uppercaseToLowercase: "Split Column by Uppercase to Lowercase"
        case .digitToNonDigit: "Split Column by Digit to Non-Digit"
        case .nonDigitToDigit: "Split Column by Non-Digit to Digit"
        }
    }

    var arguments: String {
        let lower = "each Text.Lower(_) = _ and Text.Upper(_) <> _"
        let upper = "each Text.Upper(_) = _ and Text.Lower(_) <> _"
        let digits = #"{"0".."9"}"#
        let nonDigits = "each not List.Contains(\(digits), _)"
        switch self {
        case .lowercaseToUppercase: return "\(lower), \(upper)"
        case .uppercaseToLowercase: return "\(upper), \(lower)"
        case .digitToNonDigit: return "\(digits), \(nonDigits)"
        case .nonDigitToDigit: return "\(nonDigits), \(digits)"
        }
    }
}

public struct GroupAggregate: Sendable, Equatable {
    public var name: String
    public var operation: GroupOperation
    /// Cột tính; `nil` cho phép đếm dòng.
    public var column: String?
    public init(name: String, operation: GroupOperation, column: String? = nil) {
        self.name = name; self.operation = operation; self.column = column
    }

    var m: String {
        let source = column.map(StepFactory.fieldSelector) ?? "_"
        switch operation {
        case .sum: return "{\(StepFactory.quote(name)), each List.Sum(\(source)), type nullable number}"
        case .average: return "{\(StepFactory.quote(name)), each List.Average(\(source)), type nullable number}"
        case .median: return "{\(StepFactory.quote(name)), each List.Median(\(source)), type nullable number}"
        case .min: return "{\(StepFactory.quote(name)), each List.Min(\(source))}"
        case .max: return "{\(StepFactory.quote(name)), each List.Max(\(source))}"
        case .countRows: return "{\(StepFactory.quote(name)), each Table.RowCount(_), Int64.Type}"
        case .countDistinctRows: return "{\(StepFactory.quote(name)), each Table.RowCount(Table.Distinct(_)), Int64.Type}"
        case .allRows(let sourceColumns):
            if sourceColumns.isEmpty {
                return "{\(StepFactory.quote(name)), each _, type table}"
            }
            let fields = sourceColumns.map { field -> String in
                let fieldName = MQuery.reference(to: field.name)
                if let type = field.type {
                    return "\(fieldName)=\(StepFactory.typeExprM(type))"
                }
                return "\(fieldName)=any"
            }.joined(separator: ", ")
            return "{\(StepFactory.quote(name)), each _, type table [\(fields)]}"
        }
    }
}

/// Phép trích xuất chuỗi (Wave 3C / T021).
public enum TextExtractKind: Sendable, Equatable {
    case length
    case firstCharacters(Int)
    case lastCharacters(Int)
    case beforeDelimiter(String)
    case afterDelimiter(String)
    case betweenDelimiters(start: String, end: String)

    public var stepName: String {
        switch self {
        case .length: "Calculated Text Length"
        case .firstCharacters: "Extracted First Characters"
        case .lastCharacters: "Extracted Last Characters"
        case .beforeDelimiter: "Extracted Text Before Delimiter"
        case .afterDelimiter: "Extracted Text After Delimiter"
        case .betweenDelimiters: "Extracted Text Between Delimiters"
        }
    }

    public var defaultColumnName: String {
        switch self {
        case .length: "Length"
        case .firstCharacters: "First Characters"
        case .lastCharacters: "Last Characters"
        case .beforeDelimiter: "Text Before Delimiter"
        case .afterDelimiter: "Text After Delimiter"
        case .betweenDelimiters: "Text Between Delimiters"
        }
    }

    public var resultType: String {
        if case .length = self { return "Int64.Type" }
        return "type text"
    }

    func transformExpression(_ arg: String) -> String {
        switch self {
        case .length: "Text.Length(\(arg))"
        case .firstCharacters(let n): "Text.Start(\(arg), \(n))"
        case .lastCharacters(let n): "Text.End(\(arg), \(n))"
        case .beforeDelimiter(let d): "Text.BeforeDelimiter(\(arg), \(StepFactory.quote(d)))"
        case .afterDelimiter(let d): "Text.AfterDelimiter(\(arg), \(StepFactory.quote(d)))"
        case .betweenDelimiters(let s, let e): "Text.BetweenDelimiters(\(arg), \(StepFactory.quote(s)), \(StepFactory.quote(e)))"
        }
    }
}

/// Phép trích xuất ngày (Wave 3C + Phase K4-04, Desktop 2.160).
public enum DateExtractKind: String, Sendable, Equatable, CaseIterable {
    case year, quarter, month, monthName, day, dayOfWeekName, startOfMonth, endOfMonth
    case age, dateOnly, parse, daysInMonth
    case startOfYear, endOfYear, startOfQuarter, endOfQuarter
    case weekOfYear, weekOfMonth, startOfWeek, endOfWeek, dayOfWeek, dayOfYear
    case startOfDay, endOfDay

    /// Các phép trích xuất một hàm dùng trong Column From Examples.
    public static let exampleKinds: [DateExtractKind] = [
        .year, .quarter, .month, .monthName, .day, .dayOfWeekName, .startOfMonth, .endOfMonth,
        .daysInMonth, .startOfYear, .endOfYear, .startOfQuarter, .endOfQuarter,
        .weekOfYear, .weekOfMonth, .startOfWeek, .endOfWeek, .dayOfWeek, .dayOfYear,
    ]

    public var stepName: String {
        switch self {
        case .age: "Calculated Age"
        case .dateOnly: "Extracted Date"
        case .parse: "Parsed Date"
        case .year: "Extracted Year"
        case .startOfYear: "Calculated Start of Year"
        case .endOfYear: "Calculated End of Year"
        case .quarter: "Extracted Quarter"
        case .startOfQuarter: "Calculated Start of Quarter"
        case .endOfQuarter: "Calculated End of Quarter"
        case .month: "Extracted Month"
        case .startOfMonth: "Calculated Start of Month"
        case .endOfMonth: "Calculated End of Month"
        case .daysInMonth: "Calculated Days in Month"
        case .monthName: "Extracted Month Name"
        case .weekOfYear: "Calculated Week of Year"
        case .weekOfMonth: "Calculated Week of Month"
        case .startOfWeek: "Calculated Start of Week"
        case .endOfWeek: "Calculated End of Week"
        case .day: "Extracted Day"
        case .dayOfWeek: "Calculated Day of Week"
        case .dayOfYear: "Calculated Day of Year"
        case .startOfDay: "Calculated Start of Day"
        case .endOfDay: "Calculated End of Day"
        case .dayOfWeekName: "Extracted Day Name"
        }
    }

    public var addStepName: String {
        switch self {
        case .parse: "Inserted Parsed Date"
        case .dateOnly: "Inserted Date"
        default: "Inserted \(defaultColumnName)"
        }
    }

    public var defaultColumnName: String {
        switch self {
        case .age: "Age"
        case .dateOnly: "Date"
        case .parse: "Parse"
        case .year: "Year"
        case .startOfYear: "Start of Year"
        case .endOfYear: "End of Year"
        case .quarter: "Quarter"
        case .startOfQuarter: "Start of Quarter"
        case .endOfQuarter: "End of Quarter"
        case .month: "Month"
        case .startOfMonth: "Start of Month"
        case .endOfMonth: "End of Month"
        case .daysInMonth: "Days in Month"
        case .monthName: "Month Name"
        case .weekOfYear: "Week of Year"
        case .weekOfMonth: "Week of Month"
        case .startOfWeek: "Start of Week"
        case .endOfWeek: "End of Week"
        case .day: "Day"
        case .dayOfWeek: "Day of Week"
        case .dayOfYear: "Day of Year"
        case .startOfDay: "Start of Day"
        case .endOfDay: "End of Day"
        case .dayOfWeekName: "Day Name"
        }
    }

    public var functionName: String {
        switch self {
        case .age: ""
        case .dateOnly: "DateTime.Date"
        case .parse: ""
        case .year: "Date.Year"
        case .startOfYear: "Date.StartOfYear"
        case .endOfYear: "Date.EndOfYear"
        case .quarter: "Date.QuarterOfYear"
        case .startOfQuarter: "Date.StartOfQuarter"
        case .endOfQuarter: "Date.EndOfQuarter"
        case .month: "Date.Month"
        case .startOfMonth: "Date.StartOfMonth"
        case .endOfMonth: "Date.EndOfMonth"
        case .daysInMonth: "Date.DaysInMonth"
        case .monthName: "Date.MonthName"
        case .weekOfYear: "Date.WeekOfYear"
        case .weekOfMonth: "Date.WeekOfMonth"
        case .startOfWeek: "Date.StartOfWeek"
        case .endOfWeek: "Date.EndOfWeek"
        case .day: "Date.Day"
        case .dayOfWeek: "Date.DayOfWeek"
        case .dayOfYear: "Date.DayOfYear"
        case .startOfDay: "Date.StartOfDay"
        case .endOfDay: "Date.EndOfDay"
        case .dayOfWeekName: "Date.DayOfWeekName"
        }
    }

    public var resultType: String {
        switch self {
        case .age: "type duration"
        case .year, .quarter, .month, .day, .daysInMonth, .weekOfYear, .weekOfMonth, .dayOfWeek, .dayOfYear: "Int64.Type"
        case .monthName, .dayOfWeekName: "type text"
        case .dateOnly, .parse, .startOfYear, .endOfYear, .startOfQuarter, .endOfQuarter,
             .startOfMonth, .endOfMonth, .startOfWeek, .endOfWeek, .startOfDay, .endOfDay: "type date"
        }
    }
}

// MARK: - Phase K Đợt 2 (K3 + K4) Contract Types

public enum ColumnOutput: Sendable, Equatable {
    case replace
    case add(name: String)
}

public enum ColumnParseKind: Sendable, Equatable {
    case json, xml

    public var defaultColumnName: String { self == .xml ? "XML" : "JSON" }
    var functionName: String { self == .xml ? "Xml.Tables" : "Json.Document" }
    var transformStepName: String { self == .xml ? "Parsed XML" : "Parsed JSON" }
    var addStepName: String { self == .xml ? "Inserted Parsed XML" : "Inserted Parsed JSON" }
}

public enum SplitDelimiterPosition: Sendable, Equatable {
    case leftmost, rightmost, everyOccurrence
}

public enum SplitQuoteStyle: Sendable, Equatable {
    case none, csv

    var m: String { self == .csv ? "QuoteStyle.Csv" : "QuoteStyle.None" }
}

public enum SplitTarget: Sendable, Equatable {
    case columns, rows
}

public enum NumberStatistic: String, Sendable, Equatable, CaseIterable {
    case sum, minimum, maximum, median, average, standardDeviation, count, countDistinct

    public var defaultColumnName: String {
        switch self {
        case .sum: "Addition"
        case .minimum: "Minimum"
        case .maximum: "Maximum"
        case .median: "Median"
        case .average: "Average"
        case .standardDeviation: "Standard Deviation"
        case .count: "Count"
        case .countDistinct: "Distinct Count"
        }
    }

    var transformStepName: String {
        switch self {
        case .sum: "Calculated Sum"
        case .minimum: "Calculated Minimum"
        case .maximum: "Calculated Maximum"
        case .median: "Calculated Median"
        case .average: "Calculated Average"
        case .standardDeviation: "Calculated Standard Deviation"
        case .count: "Calculated Count"
        case .countDistinct: "Calculated Distinct Count"
        }
    }

    var addStepName: String {
        switch self {
        case .sum: "Inserted Sum"
        case .minimum: "Inserted Minimum"
        case .maximum: "Inserted Maximum"
        case .median: "Inserted Median"
        case .average: "Inserted Average"
        case .standardDeviation: "Inserted Standard Deviation"
        case .count: "Inserted Count"
        case .countDistinct: "Inserted Distinct Count"
        }
    }

    var resultType: String {
        switch self {
        case .count, .countDistinct: "Int64.Type"
        default: "type number"
        }
    }

    func mExpression(target: String) -> String {
        switch self {
        case .sum: "List.Sum(\(target))"
        case .minimum: "List.Min(\(target))"
        case .maximum: "List.Max(\(target))"
        case .median: "List.Median(\(target))"
        case .average: "List.Average(\(target))"
        case .standardDeviation: "List.StandardDeviation(\(target))"
        case .count: "List.NonNullCount(\(target))"
        case .countDistinct: "List.NonNullCount(List.Distinct(\(target)))"
        }
    }
}

public enum NumberArithmetic: String, Sendable, Equatable, CaseIterable {
    case add, subtract, multiply, divide, integerDivide, modulo, percentage, percentOf

    public var defaultColumnName: String {
        switch self {
        case .add: "Addition"
        case .subtract: "Subtraction"
        case .multiply: "Multiplication"
        case .divide: "Division"
        case .integerDivide: "Integer-Division"
        case .modulo: "Modulo"
        case .percentage: "Percentage"
        case .percentOf: "Percent Of"
        }
    }

    var transformStepName: String {
        switch self {
        case .add: "Added to Column"
        case .subtract: "Subtracted from Column"
        case .multiply: "Multiplied Column"
        case .divide: "Divided Column"
        case .integerDivide: "Integer-Divided Column"
        case .modulo: "Calculated Modulo"
        case .percentage: "Calculated Percentage"
        case .percentOf: "Calculated Percent Of"
        }
    }

    var addStepName: String {
        switch self {
        case .add: "Inserted Addition"
        case .subtract: "Inserted Subtraction"
        case .multiply: "Inserted Multiplication"
        case .divide: "Inserted Division"
        case .integerDivide: "Inserted Integer-Division"
        case .modulo: "Inserted Modulo"
        case .percentage: "Inserted Percentage"
        case .percentOf: "Inserted Percent Of"
        }
    }

    var resultType: String {
        self == .integerDivide ? "Int64.Type" : "type number"
    }

    func binaryExpression(lhs: String, rhs: String) -> String {
        switch self {
        case .add: "\(lhs) + \(rhs)"
        case .subtract: "\(lhs) - \(rhs)"
        case .multiply: "\(lhs) * \(rhs)"
        case .divide: "\(lhs) / \(rhs)"
        case .integerDivide: "Number.IntegerDivide(\(lhs), \(rhs))"
        case .modulo: "Number.Mod(\(lhs), \(rhs))"
        case .percentage: "\(lhs) * \(rhs) / 100"
        case .percentOf: "\(lhs) / \(rhs) * 100"
        }
    }
}

public enum NumberOperand: Sendable, Equatable {
    case constant(Double)
    case column(String)
    case parameter(String)

    var m: String {
        switch self {
        case .constant(let v): MLiteral.number(v).m
        case .column(let c): StepFactory.fieldSelector(c)
        case .parameter(let name): MQuery.reference(to: name)
        }
    }
}

public enum NumberUnaryOperation: Sendable, Equatable {
    case absolute, power(NumberOperand), square, squareRoot, cube, exponent
    case naturalLogarithm, logarithmBase10, factorial
    case sine, cosine, tangent, arcSine, arcCosine, arcTangent
    case round(digits: Int), roundBy(NumberOperand), roundUp, roundDown
    case isEven, isOdd, sign

    public var defaultColumnName: String {
        switch self {
        case .absolute: "Absolute Value"
        case .power: "Power"
        case .square: "Square"
        case .squareRoot: "Square Root"
        case .cube: "Cube"
        case .exponent: "Exponent"
        case .naturalLogarithm: "Natural Logarithm"
        case .logarithmBase10: "Base-10 Logarithm"
        case .factorial: "Factorial"
        case .sine: "Sine"
        case .cosine: "Cosine"
        case .tangent: "Tangent"
        case .arcSine: "Arcsine"
        case .arcCosine: "Arccosine"
        case .arcTangent: "Arctangent"
        case .round, .roundBy: "Round"
        case .roundUp: "Round Up"
        case .roundDown: "Round Down"
        case .isEven: "Is Even"
        case .isOdd: "Is Odd"
        case .sign: "Sign"
        }
    }

    var transformStepName: String {
        switch self {
        case .absolute: "Calculated Absolute Value"
        case .power: "Calculated Power"
        case .square: "Calculated Square"
        case .squareRoot: "Calculated Square Root"
        case .cube: "Calculated Cube"
        case .exponent: "Calculated Exponent"
        case .naturalLogarithm: "Calculated Natural Logarithm"
        case .logarithmBase10: "Calculated Base 10 Logarithm"
        case .factorial: "Calculated Factorial"
        case .sine: "Calculated Sine"
        case .cosine: "Calculated Cosine"
        case .tangent: "Calculated Tangent"
        case .arcSine: "Calculated Arcsine"
        case .arcCosine: "Calculated Arccosine"
        case .arcTangent: "Calculated Arctangent"
        case .round, .roundBy: "Rounded Off"
        case .roundUp: "Rounded Up"
        case .roundDown: "Rounded Down"
        case .isEven: "Checked Is Even"
        case .isOdd: "Checked Is Odd"
        case .sign: "Extracted Sign"
        }
    }

    var addStepName: String {
        switch self {
        case .round, .roundBy: "Inserted Rounding"
        default: "Inserted \(defaultColumnName)"
        }
    }

    var resultType: String {
        switch self {
        case .roundUp, .roundDown, .sign: "Int64.Type"
        case .isEven, .isOdd: "type logical"
        default: "type number"
        }
    }

    /// Hàm truyền cho `Table.TransformColumns` (tên hàm trực tiếp hoặc `each ...`).
    func transformArg() -> String {
        switch self {
        case .absolute: "Number.Abs"
        case .power(let op): "each Number.Power(_, \(op.m))"
        case .square: "each Number.Power(_, 2)"
        case .squareRoot: "Number.Sqrt"
        case .cube: "each Number.Power(_, 3)"
        case .exponent: "Number.Exp"
        case .naturalLogarithm: "Number.Ln"
        case .logarithmBase10: "Number.Log10"
        case .factorial: "Number.Factorial"
        case .sine: "Number.Sin"
        case .cosine: "Number.Cos"
        case .tangent: "Number.Tan"
        case .arcSine: "Number.Asin"
        case .arcCosine: "Number.Acos"
        case .arcTangent: "Number.Atan"
        case .round(let digits): "each Number.Round(_, \(digits))"
        case .roundBy(let op): "each Number.Round(_, \(op.m))"
        case .roundUp: "Number.RoundUp"
        case .roundDown: "Number.RoundDown"
        case .isEven: "Number.IsEven"
        case .isOdd: "Number.IsOdd"
        case .sign: "Number.Sign"
        }
    }

    /// Biểu thức thân `each` cho `Table.AddColumn`.
    func addBody(field: String) -> String {
        switch self {
        case .absolute: "Number.Abs(\(field))"
        case .power(let op): "Number.Power(\(field), \(op.m))"
        case .square: "Number.Power(\(field), 2)"
        case .squareRoot: "Number.Sqrt(\(field))"
        case .cube: "Number.Power(\(field), 3)"
        case .exponent: "Number.Exp(\(field))"
        case .naturalLogarithm: "Number.Ln(\(field))"
        case .logarithmBase10: "Number.Log10(\(field))"
        case .factorial: "Number.Factorial(\(field))"
        case .sine: "Number.Sin(\(field))"
        case .cosine: "Number.Cos(\(field))"
        case .tangent: "Number.Tan(\(field))"
        case .arcSine: "Number.Asin(\(field))"
        case .arcCosine: "Number.Acos(\(field))"
        case .arcTangent: "Number.Atan(\(field))"
        case .round(let digits): "Number.Round(\(field), \(digits))"
        case .roundBy(let op): "Number.Round(\(field), \(op.m))"
        case .roundUp: "Number.RoundUp(\(field))"
        case .roundDown: "Number.RoundDown(\(field))"
        case .isEven: "Number.IsEven(\(field))"
        case .isOdd: "Number.IsOdd(\(field))"
        case .sign: "Number.Sign(\(field))"
        }
    }
}

public enum TemporalSubtractKind: Sendable, Equatable {
    case date, time, duration

    public var defaultColumnName: String { "Subtraction" }

    var addStepName: String {
        switch self {
        case .date: "Inserted Date Subtraction"
        case .time: "Inserted Time Subtraction"
        case .duration: "Inserted Duration Subtraction"
        }
    }
}

public enum DateExtremum: Sendable, Equatable {
    case earliest, latest

    var stepName: String { self == .earliest ? "Calculated Earliest" : "Calculated Latest" }
    var listFunction: String { self == .earliest ? "List.Min" : "List.Max" }
}

public enum TimeExtractKind: String, Sendable, Equatable, CaseIterable {
    case timeOnly, localTime, parse, hour, startOfHour, endOfHour, minute, second

    public var defaultColumnName: String {
        switch self {
        case .timeOnly: "Time"
        case .localTime: "Local Time"
        case .parse: "Parse"
        case .hour: "Hour"
        case .startOfHour: "Start of Hour"
        case .endOfHour: "End of Hour"
        case .minute: "Minute"
        case .second: "Second"
        }
    }

    var transformStepName: String {
        switch self {
        case .timeOnly: "Extracted Time"
        case .localTime: "Calculated Local Time"
        case .parse: "Parsed Time"
        case .hour: "Extracted Hour"
        case .startOfHour: "Calculated Start of Hour"
        case .endOfHour: "Calculated End of Hour"
        case .minute: "Extracted Minute"
        case .second: "Extracted Second"
        }
    }

    var addStepName: String {
        switch self {
        case .parse: "Inserted Parsed Time"
        default: "Inserted \(defaultColumnName)"
        }
    }

    var resultType: String {
        switch self {
        case .timeOnly, .parse, .startOfHour, .endOfHour: "type time"
        case .localTime: "type datetimezone"
        case .hour, .minute: "Int64.Type"
        case .second: "type number"
        }
    }

    var functionName: String {
        switch self {
        case .timeOnly: "DateTime.Time"
        case .localTime: "DateTimeZone.ToLocal"
        case .parse: ""
        case .hour: "Time.Hour"
        case .startOfHour: "Time.StartOfHour"
        case .endOfHour: "Time.EndOfHour"
        case .minute: "Time.Minute"
        case .second: "Time.Second"
        }
    }
}

public enum DurationScale: Sendable, Equatable {
    case multiply, divide

    public var defaultColumnName: String { self == .multiply ? "Multiplication" : "Division" }
    var transformStepName: String { self == .multiply ? "Multiplied Column" : "Divided Column" }
    var addStepName: String { self == .multiply ? "Inserted Multiplication" : "Inserted Division" }
    var opSymbol: String { self == .multiply ? "*" : "/" }
}

public enum DurationStatistic: String, Sendable, Equatable, CaseIterable {
    case sum, minimum, maximum, median, average

    var stepName: String {
        switch self {
        case .sum: "Calculated Sum"
        case .minimum: "Calculated Minimum"
        case .maximum: "Calculated Maximum"
        case .median: "Calculated Median"
        case .average: "Calculated Average"
        }
    }

    var listFunction: String {
        switch self {
        case .sum: "List.Sum"
        case .minimum: "List.Min"
        case .maximum: "List.Max"
        case .median: "List.Median"
        case .average: "List.Average"
        }
    }
}

public enum DurationExtractKind: String, Sendable, Equatable, CaseIterable {
    case days, hours, minutes, seconds, totalYears, totalDays, totalHours, totalMinutes, totalSeconds

    public var defaultColumnName: String {
        switch self {
        case .days: "Days"
        case .hours: "Hours"
        case .minutes: "Minutes"
        case .seconds: "Seconds"
        case .totalYears: "Total Years"
        case .totalDays: "Total Days"
        case .totalHours: "Total Hours"
        case .totalMinutes: "Total Minutes"
        case .totalSeconds: "Total Seconds"
        }
    }

    var transformStepName: String {
        switch self {
        case .days: "Extracted Days"
        case .hours: "Extracted Hours"
        case .minutes: "Extracted Minutes"
        case .seconds: "Extracted Seconds"
        case .totalYears: "Calculated Total Years"
        case .totalDays: "Calculated Total Days"
        case .totalHours: "Calculated Total Hours"
        case .totalMinutes: "Calculated Total Minutes"
        case .totalSeconds: "Calculated Total Seconds"
        }
    }

    var addStepName: String { "Inserted \(defaultColumnName)" }

    var resultType: String {
        switch self {
        case .days, .hours, .minutes: "Int64.Type"
        default: "type number"
        }
    }

    var functionName: String {
        switch self {
        case .days: "Duration.Days"
        case .hours: "Duration.Hours"
        case .minutes: "Duration.Minutes"
        case .seconds: "Duration.Seconds"
        case .totalYears: ""
        case .totalDays: "Duration.TotalDays"
        case .totalHours: "Duration.TotalHours"
        case .totalMinutes: "Duration.TotalMinutes"
        case .totalSeconds: "Duration.TotalSeconds"
        }
    }
}

public enum FilterOperator: String, Sendable, Equatable, CaseIterable {
    case equals, notEquals, greaterThan, greaterThanOrEqual, lessThan, lessThanOrEqual
    case beginsWith, notBeginsWith, endsWith, notEndsWith, contains, notContains
    case isInNext, isInPrevious, isEarliest, isLatest, isNotEarliest, isNotLatest
    case isInYear, isInQuarter, isInMonth, isInWeek, isInDay, isInHour, isInMinute, isInSecond

    /// Đơn vị của toán tử `is in year`… `is in second`.
    public var periodUnit: DateUnit? {
        switch self {
        case .isInYear: .year
        case .isInQuarter: .quarter
        case .isInMonth: .month
        case .isInWeek: .week
        case .isInDay: .day
        case .isInHour: .hour
        case .isInMinute: .minute
        case .isInSecond: .second
        default: nil
        }
    }

    /// `is in the next`, `is in the previous`: nhận số kỳ và đơn vị.
    public var takesCount: Bool { self == .isInNext || self == .isInPrevious }

    /// Bốn toán tử so với giá trị sớm nhất, muộn nhất của cột.
    public var extreme: (latest: Bool, excludes: Bool)? {
        switch self {
        case .isEarliest: (false, false)
        case .isLatest: (true, false)
        case .isNotEarliest: (false, true)
        case .isNotLatest: (true, true)
        default: nil
        }
    }
}

/// Đơn vị thời gian của bộ lọc tương đối; tên hàm M ghép từ đây (`Date.IsInNextNDays`).
public enum DateUnit: String, Sendable, Equatable, CaseIterable {
    case year, quarter, month, week, day, hour, minute, second

    public var mName: String { rawValue.prefix(1).uppercased() + rawValue.dropFirst() }

    public var namespace: String {
        switch self {
        case .hour, .minute, .second: "DateTime"
        default: "Date"
        }
    }
}

/// Lựa chọn của `is in year`…: kỳ trước, kỳ này, kỳ sau, từ đầu năm, hay quý/tháng số mấy.
public enum DatePeriod: Hashable, Sendable {
    case previous, current, next, yearToDate
    case number(Int)

    /// Thứ tự trong hộp Filter Rows của Desktop (đã xem ở `year`; [SUY ĐOÁN] cho đơn vị khác).
    public static func choices(for unit: DateUnit) -> [DatePeriod] {
        let relative: [DatePeriod] = [.previous, .current, .next]
        return switch unit {
        case .year: relative + [.yearToDate]
        case .quarter: relative + (1...4).map { .number($0) }
        case .month: relative + (1...12).map { .number($0) }
        default: relative
        }
    }
}

public enum FilterJoin: Sendable, Equatable {
    case and, or
}

public struct FilterClause: Sendable, Equatable {
    public var op: FilterOperator
    public var value: MLiteral
    /// Trong Advanced, ghi đè cột mặc định của lệnh.
    public var column: String?
    /// Nối với mệnh đề trước. Dòng đầu bỏ qua giá trị này.
    public var join: FilterJoin?
    /// Đơn vị của `is in the next`, `is in the previous`.
    public var unit: DateUnit
    /// Lựa chọn của `is in year`….
    public var period: DatePeriod

    public init(op: FilterOperator, value: MLiteral = .null, column: String? = nil, join: FilterJoin? = nil, unit: DateUnit = .day,
                period: DatePeriod = .previous) {
        self.op = op
        self.value = value
        self.column = column
        self.join = join
        self.unit = unit
        self.period = period
    }
}

public enum ConditionalOperand: Sendable, Equatable {
    case literal(MLiteral)
    case column(String)

    var m: String {
        switch self {
        case .literal(let lit): lit.m
        case .column(let col): StepFactory.fieldSelector(col)
        }
    }
}

public struct ConditionalClause: Sendable, Equatable {
    public var column: String
    public var op: FilterOperator
    public var compareTo: ConditionalOperand
    public var result: ConditionalOperand

    public init(column: String, op: FilterOperator, compareTo: ConditionalOperand, result: ConditionalOperand) {
        self.column = column
        self.op = op
        self.compareTo = compareTo
        self.result = result
    }
}

public enum FunctionArgumentValue: Sendable, Equatable {
    case literal(MLiteral)
    case column(String)
    case query(String)

    var m: String {
        switch self {
        case .literal(let lit): lit.m
        case .column(let col): StepFactory.fieldSelector(col)
        case .query(let name): MQuery.reference(to: name)
        }
    }
}

public struct FunctionArgument: Sendable, Equatable {
    public var parameter: String
    public var value: FunctionArgumentValue

    public init(parameter: String, value: FunctionArgumentValue) {
        self.parameter = parameter
        self.value = value
    }
}

public struct FuzzyMergeOptions: Sendable, Equatable {
    public var threshold: Double
    public var ignoreCase: Bool
    public var matchByCombiningTextParts: Bool

    public init(threshold: Double = 0.8, ignoreCase: Bool = true, matchByCombiningTextParts: Bool = true) {
        self.threshold = threshold
        self.ignoreCase = ignoreCase
        self.matchByCombiningTextParts = matchByCombiningTextParts
    }
}

public enum StepCommand: Sendable, Equatable {
    case promoteHeaders
    case changeType([ColumnTypeChange], culture: String? = nil)
    case sortRows([SortKey])
    case removeColumns([String])
    case selectColumns([String])
    case reorderColumns([String])
    case duplicateColumn(column: String, newName: String)
    case renameColumns([ColumnRename])
    /// `wholeValue`: hộp kiểu Any của Desktop (cột khác kiểu), chữ vẫn thay cả giá trị.
    case replaceValue(old: MLiteral, new: MLiteral, columns: [String], wholeValue: Bool = false)
    /// Lọc theo danh sách giá trị (mũi tên cột): `[Cột] = v1 or [Cột] = v2`.
    case filterEquals(column: String, values: [MLiteral])
    /// Filter Rows: dùng cột và phép nối của lệnh khi mệnh đề không ghi đè.
    case filterRows(column: String, clauses: [FilterClause], join: FilterJoin)
    case excludeValues(column: String, values: [MLiteral])
    /// Is Earliest / Is Latest / Is Not … (quan sát trên Desktop: so với `List.Min`, `List.Max` của cột ở bước trước).
    case filterExtreme(column: String, latest: Bool, excludes: Bool)
    case removeEmpty(column: String)
    /// Sum, Product của nhiều cột số ở menu tiêu đề: thêm cột `name`.
    case combineNumbers(columns: [String], product: Bool, name: String)
    /// Chỉ số dòng từ 0. Truyền nil để lấy cả cột.
    case drillDown(column: String, row: Int?)
    case addIndexColumn(start: Int, step: Int)
    case addCustomColumn(name: String, formula: String)
    case reverseRows
    case fillDown([String])
    /// [SUY ĐOÁN] tên bước "Filled Up".
    case fillUp([String])
    case splitByDelimiter(column: String, delimiter: String, into: [String],
                          position: SplitDelimiterPosition = .everyOccurrence,
                          quoteStyle: SplitQuoteStyle = .csv,
                          target: SplitTarget = .columns)
    case splitByPositions(column: String, positions: [Int], into: [String])
    case splitByTransition(column: String, transition: TextSplitTransition)
    case format(TextFormat, columns: [String], output: ColumnOutput = .replace)
    /// Group By cơ bản, Count Rows.
    case groupByCount(keys: [String], newColumn: String)
    case unpivotColumns(keep: [String], attribute: String = "Attribute", value: String = "Value")
    case unpivotOtherColumns(keep: [String], attribute: String = "Attribute", value: String = "Value")
    case unpivotSelectedColumns([String], attribute: String = "Attribute", value: String = "Value")
    case pivot(attributeColumn: String, valueColumn: String, aggregation: PivotAggregation = .sum,
               convertAttributeToText: Bool = false)
    case removeDuplicates([String])
    case keepDuplicates([String])
    case keepTopRows(Int)
    case keepBottomRows(Int)
    case keepRowRange(offset: Int, count: Int)
    case removeTopRows(Int)
    case removeBottomRows(Int)
    case removeAlternateRows(offset: Int, remove: Int, keep: Int)
    case removeBlankRows
    case keepErrorRows([String])
    case removeErrorRows([String])
    case replaceErrors([ErrorReplacement])
    /// Merge Queries (Desktop 2.159/2.160): `Table.NestedJoin` hoặc `Table.FuzzyNestedJoin` khi `fuzzy != nil`.
    case merge(otherQuery: String, leftKeys: [String], rightKeys: [String], kind: JoinChoice, newColumn: String, fuzzy: FuzzyMergeOptions? = nil)
    /// Mở cột bảng lồng sau Merge [SUY ĐOÁN]; `prefixed` đặt tên mới `Cột.tên` như mặc định của Desktop.
    case expandColumn(column: String, names: [String], prefixed: Bool)
    /// Mở cột bản ghi (Desktop, VM-F7a: bước `Expanded <cột>`, `Table.ExpandRecordColumn(prev, cột, {trường}, {tên mới})`); `prefixed` đặt
    /// tên `Cột.trường`, không tiền tố thì tên mới bằng tên trường (cột `Column1` của bước đổi danh sách thành bảng).
    case expandRecord(column: String, fields: [String], prefixed: Bool)
    /// Mở cột danh sách thành dòng mới (Desktop, VM-F7a: `Table.ExpandListColumn(prev, cột)`, bước `Expanded <cột>`).
    case expandList(column: String)
    /// Append Queries (Desktop, VM-F4: bước `Appended Query`, `Table.Combine({prev, Q})`).
    case append(queries: [String])
    /// Group By nhiều khoá, nhiều phép tổng hợp (Desktop, VM-F4: bước `Grouped Rows`; Count Rows quan sát nguyên văn, Sum/Average/... theo dạng đã biết [SUY ĐOÁN]).
    case groupBy(keys: [String], aggregates: [GroupAggregate])
    /// Wave 3C (T021): Tách cột theo số ký tự lặp lại.
    case splitByRepeatedLengths(column: String, length: Int, into: [String])
    /// Wave 3C (T021): Trích xuất chuỗi (Transform tại chỗ hoặc Add Column thành cột mới).
    case extractText(column: String, kind: TextExtractKind, newColumnName: String? = nil)
    /// Wave 3C (T021) + Phase K4-04: Trích xuất phần ngày (Transform tại chỗ hoặc Add Column thành cột mới).
    case extractDate(column: String, kind: DateExtractKind, newColumnName: String? = nil, sourceType: MColumnType? = nil)
    /// Phase K5-01 (REA `AddConditionalColumnFormula`): `Table.AddColumn(prev, name, each if ... then ... else ...)`.
    case conditionalColumn(name: String, clauses: [ConditionalClause], otherwise: ConditionalOperand)
    /// Phase K5-02 (REA `GenericInvokeFormula`): `Table.AddColumn(prev, name, each Func(args...))`.
    case invokeFunction(name: String, function: String, arguments: [FunctionArgument])
    // MARK: Phase K Đợt 2 (K3 + K4)
    case transpose
    case countRows
    case detectType([ColumnTypeChange])
    case mergeColumns(columns: [String], separator: String, outputName: String,
                      nonTextColumns: [String] = [], keepSourceColumns: Bool = false)
    case parse(columns: [String], kind: ColumnParseKind, output: ColumnOutput = .replace)
    case addPrefix(column: String, prefix: String, isParameter: Bool = false, output: ColumnOutput = .replace)
    case addSuffix(column: String, suffix: String, isParameter: Bool = false, output: ColumnOutput = .replace)
    case numberStatistic(columns: [String], statistic: NumberStatistic, output: ColumnOutput = .replace)
    case numberArithmetic(column: String, operation: NumberArithmetic, operands: [NumberOperand],
                          output: ColumnOutput = .replace)
    case numberUnary(columns: [String], operation: NumberUnaryOperation, output: ColumnOutput = .replace)
    case dateExtremum(column: String, kind: DateExtremum, output: ColumnOutput = .replace)
    case extractTime(column: String, kind: TimeExtractKind, output: ColumnOutput = .replace, sourceType: MColumnType? = nil)
    case timeExtremum(column: String, kind: DateExtremum, output: ColumnOutput = .replace)
    case extractDuration(column: String, kind: DurationExtractKind, output: ColumnOutput = .replace)
    case scaleDuration(column: String, operation: DurationScale, factor: Double, factorParameter: String? = nil, output: ColumnOutput = .replace)
    case durationStatistic(column: String, statistic: DurationStatistic)
    case combineDateAndTime(dateColumn: String, timeColumn: String, output: ColumnOutput = .replace, outputName: String = "Merged")
    case subtractTemporal(leftColumn: String, rightColumn: String, kind: TemporalSubtractKind, outputName: String = "Subtraction")
    // MARK: Phase O Nhóm 1 (O1-05)
    case runPythonScript(script: String)
    case runRScript(script: String)
}

public enum StepFactory {
    /// Bước (một hoặc hai) cho lệnh `command` áp lên bước `previous`. `existingNames` để tên không trùng ("Changed Type1").
    /// `currentQuery`: tên truy vấn đang sửa; Append chọn chính nó thì dùng bước liền trước (Desktop ghi `Table.Combine({prev, prev})`).
    public static func steps(for command: StepCommand, after previous: String, existingNames: Set<String>,
                             currentQuery: String? = nil) -> [MStep] {
        let p = MQuery.reference(to: previous)
        func make(_ base: String, _ expression: String, taken: Set<String> = []) -> MStep {
            MStep(name: uniqueName(base, existing: existingNames.union(taken)), expression: expression)
        }
        func list(_ names: [String]) -> String { "{" + names.map(quote).joined(separator: ", ") + "}" }
        func namedSplit(_ name: String, column: String, splitter: String, into: [String]) -> [MStep] {
            let split = make(name, "Table.SplitColumn(\(p), \(quote(column)), \(splitter), \(list(into)))")
            let changes = typePairs(into.map { ColumnTypeChange(column: $0, type: .text) })
            let retype = make("Changed Type", "Table.TransformColumnTypes(\(MQuery.reference(to: split.name)),\(changes))",
                              taken: [split.name])
            return [split, retype]
        }

        switch command {
        case .promoteHeaders:
            return [make("Promoted Headers", "Table.PromoteHeaders(\(p), [PromoteAllScalars=true])")]
        case .changeType(let changes, let culture):
            let pairs = typePairs(changes)
            if let culture {
                return [make("Changed Type with Locale", "Table.TransformColumnTypes(\(p), \(pairs), \(quote(culture)))")]
            }
            return [make("Changed Type", "Table.TransformColumnTypes(\(p),\(pairs))")]
        case .sortRows(let keys):
            let pairs = keys.map { "{\(quote($0.column)), \($0.descending ? "Order.Descending" : "Order.Ascending")}" }
            return [make("Sorted Rows", "Table.Sort(\(p),{\(pairs.joined(separator: ", "))})")]
        case .removeColumns(let columns):
            return [make("Removed Columns", "Table.RemoveColumns(\(p),\(list(columns)))")]
        case .selectColumns(let columns):
            return [make("Removed Other Columns", "Table.SelectColumns(\(p),\(list(columns)))")]
        case .reorderColumns(let columns):
            return [make("Reordered Columns", "Table.ReorderColumns(\(p),\(list(columns)))")]
        case .duplicateColumn(let column, let newName):
            return [make("Duplicated Column", "Table.DuplicateColumn(\(p),\(quote(column)), \(quote(newName)))")]
        case .renameColumns(let renames):
            let pairs = renames.map { "{\(quote($0.old)), \(quote($0.new))}" }
            return [make("Renamed Columns", "Table.RenameColumns(\(p),{\(pairs.joined(separator: ", "))})")]
        case .replaceValue(let old, let new, let columns, let wholeValue):
            var replacer = "Replacer.ReplaceValue"
            if !wholeValue, case .text = old, case .text = new { replacer = "Replacer.ReplaceText" }
            return [make("Replaced Value", "Table.ReplaceValue(\(p),\(old.m),\(new.m),\(replacer),\(list(columns)))")]
        case .filterEquals:
            guard let condition = valueCondition(for: command) else { return [] }
            return [make("Filtered Rows", "Table.SelectRows(\(p), each (\(condition)))")]
        case .filterExtreme(let column, let latest, let excludes):
            let name = uniqueName(latest ? "latest" : "earliest", existing: existingNames)
            let field = fieldSelector(column)
            let bound = "\(latest ? "List.Max" : "List.Min")(\(p)\(field))"
            return [make("Filtered Rows", "Table.SelectRows(\(p), let \(name) = \(bound) in each \(field) \(excludes ? "<>" : "=") \(name))")]
        case .filterRows(let column, let clauses, let join):
            guard !clauses.isEmpty else { return [] }
            // Sớm nhất, muộn nhất: Desktop khai `let` trước `each`, mỗi giới hạn một biến.
            var bounds: [(name: String, definition: String)] = []
            let condition = clauses.enumerated().map { index, clause in
                let target = clause.column ?? column
                var predicate: String
                if let extreme = clause.op.extreme {
                    let field = fieldSelector(target)
                    let definition = "\(extreme.latest ? "List.Max" : "List.Min")(\(p)\(field))"
                    let name = bounds.first { $0.definition == definition }?.name
                        ?? uniqueName(extreme.latest ? "latest" : "earliest", existing: existingNames.union(bounds.map(\.name)))
                    if !bounds.contains(where: { $0.name == name }) { bounds.append((name, definition)) }
                    predicate = "\(field) \(extreme.excludes ? "<>" : "=") \(name)"
                } else {
                    predicate = filterPredicate(clause, column: target)
                }
                guard index > 0 else { return predicate }
                let separator = (clause.join ?? join) == .and ? "and" : "or"
                return "\(separator) \(predicate)"
            }.joined(separator: " ")
            let declarations = bounds.map { "\($0.name) = \($0.definition)" }.joined(separator: ", ")
            let body = bounds.isEmpty ? "each \(condition)" : "let \(declarations) in each \(condition)"
            return [make("Filtered Rows", "Table.SelectRows(\(p), \(body))")]
        case .combineNumbers(let columns, let product, let name):
            guard columns.count > 1, !name.isEmpty else { return [] }
            let values = columns.map(fieldSelector).joined(separator: ", ")
            return [make(product ? "Inserted Multiplication" : "Inserted Sum",
                         "Table.AddColumn(\(p), \(quote(name)), each \(product ? "List.Product" : "List.Sum")({\(values)}), type number)")]
        case .excludeValues:
            guard let condition = valueCondition(for: command) else { return [] }
            return [make("Filtered Rows", "Table.SelectRows(\(p), each (\(condition)))")]
        case .removeEmpty(let column):
            let field = fieldSelector(column)
            return [make("Filtered Rows", "Table.SelectRows(\(p), each \(field) <> null and \(field) <> \"\")")]
        case .drillDown(let column, let row):
            guard !column.isEmpty, row.map({ $0 >= 0 }) ?? true else { return [] }
            let item = row.map { "{\($0)}" } ?? ""
            let queryName = currentQuery.map { Set([$0]) } ?? []
            return [make(column, "\(p)\(item)\(fieldSelector(column))", taken: queryName)]
        case .addIndexColumn(let start, let step):
            return [make("Added Index", "Table.AddIndexColumn(\(p), \"Index\", \(start), \(step), Int64.Type)")]
        case .addCustomColumn(let name, let formula):
            return [make("Added Custom", "Table.AddColumn(\(p), \(quote(name)), each \(formula))")]
        case .reverseRows:
            return [make("Reversed Rows", "Table.ReverseRows(\(p))")]
        case .fillDown(let columns):
            return [make("Filled Down", "Table.FillDown(\(p),\(list(columns)))")]
        case .fillUp(let columns):
            return [make("Filled Up", "Table.FillUp(\(p),\(list(columns)))")]
        case .splitByDelimiter(let column, let delimiter, let into, let position, let quoteStyle, let target):
            let splitter: String
            switch position {
            case .everyOccurrence:
                splitter = "Splitter.SplitTextByDelimiter(\(quote(delimiter)), \(quoteStyle.m))"
            case .leftmost:
                splitter = "Splitter.SplitTextByEachDelimiter({\(quote(delimiter))}, \(quoteStyle.m), false)"
            case .rightmost:
                splitter = "Splitter.SplitTextByEachDelimiter({\(quote(delimiter))}, \(quoteStyle.m), true)"
            }
            switch target {
            case .columns:
                guard !into.isEmpty else { return [] }
                return namedSplit("Split Column by Delimiter", column: column, splitter: splitter, into: into)
            case .rows:
                let itemTypeExpr = "let itemType = (type nullable text) meta [Serialized.Text = true] in type {itemType}"
                let split = make("Split Column by Delimiter",
                                 "Table.ExpandListColumn(Table.TransformColumns(\(p), {{\(quote(column)), \(splitter), \(itemTypeExpr)}}), \(quote(column)))")
                let retype = make("Changed Type",
                                  "Table.TransformColumnTypes(\(MQuery.reference(to: split.name)),{{\(quote(column)), type text}})",
                                  taken: [split.name])
                return [split, retype]
            }
        case .splitByPositions(let column, let positions, let into):
            let offsets = positions.map(String.init).joined(separator: ", ")
            return namedSplit("Split Column by Positions", column: column,
                              splitter: "Splitter.SplitTextByPositions({\(offsets)})", into: into)
        case .splitByTransition(let column, let transition):
            let splitter = uniqueName("SplitText", existing: existingNames)
            let inputValues = uniqueName("SplitInput", existing: existingNames)
            let width = uniqueName("SplitWidth", existing: existingNames)
            let existingColumns = uniqueName("ExistingColumns", existing: existingNames)
            let candidates = uniqueName("AvailableNames", existing: existingNames)
            let names = uniqueName("SplitNames", existing: existingNames)
            let expression = """
                let
                    \(splitter) = Splitter.SplitTextByCharacterTransition(\(transition.arguments)),
                    \(inputValues) = \(p)[#\(quote(column))],
                    \(width) = List.Max({1} & List.Transform(List.Numbers(0, Table.RowCount(\(p))), each try List.Count(\(splitter)(\(inputValues){_})) otherwise 0)),
                    \(existingColumns) = Table.ColumnNames(\(p)),
                    \(candidates) = List.Select(List.Transform(List.Numbers(1, \(width) + List.Count(\(existingColumns))), each \(quote(column + ".")) & Text.From(_)), each not List.Contains(\(existingColumns), _)),
                    \(names) = List.Transform(List.Numbers(0, \(width)), each \(candidates){_})
                in
                    Table.SplitColumn(\(p), \(quote(column)), \(splitter), \(names))
                """
            return [make(transition.stepName, expression)]
        case .format(let format, let columns, let output):
            switch output {
            case .replace:
                guard !columns.isEmpty else { return [] }
                let pairs = columns.map { "{\(quote($0)), \(format.function), type text}" }
                return [make(format.stepName, "Table.TransformColumns(\(p),{\(pairs.joined(separator: ", "))})")]
            case .add(let name):
                guard let col = columns.first, !name.isEmpty else { return [] }
                return [make(format.addStepName, "Table.AddColumn(\(p), \(quote(name)), each \(format.function)(\(fieldSelector(col))), type text)")]
            }
        case .groupByCount(let keys, let newColumn):
            return [make("Grouped Rows", "Table.Group(\(p), \(list(keys)), {{\(quote(newColumn)), each Table.RowCount(_), Int64.Type}})")]
        case .unpivotColumns(let keep, let attribute, let value), .unpivotOtherColumns(let keep, let attribute, let value):
            let name = if case .unpivotOtherColumns = command { "Unpivoted Other Columns" } else { "Unpivoted Columns" }
            return [make(name, "Table.UnpivotOtherColumns(\(p), \(list(keep)), \(quote(attribute)), \(quote(value)))")]
        case .unpivotSelectedColumns(let columns, let attribute, let value):
            return [make("Unpivoted Columns", "Table.Unpivot(\(p), \(list(columns)), \(quote(attribute)), \(quote(value)))")]
        case .pivot(let attribute, let value, let aggregation, let convertAttributeToText):
            let source = convertAttributeToText
                ? "Table.TransformColumnTypes(\(p),{{\(quote(attribute)), type text}})"
                : p
            let field = MQuery.reference(to: attribute)
            let function = aggregation == .noAggregation ? "" : ", \(aggregation.rawValue)"
            return [make("Pivoted Column",
                         "Table.Pivot(\(source), List.Distinct(\(source)[\(field)]), \(quote(attribute)), \(quote(value))\(function))")]
        case .removeDuplicates(let columns):
            return [make("Removed Duplicates", "Table.Distinct(\(p), \(list(columns)))")]
        case .keepDuplicates(let columns):
            let keys = list(columns)
            let count = uniqueName("Count", existing: Set(columns))
            let groups = "Table.Group(\(p), \(keys), {{\(quote(count)), each Table.RowCount(_), Int64.Type}})"
            let duplicates = "Table.SelectRows(\(groups), each [\(count)] > 1)"
            let existingColumns = uniqueName("ExistingColumns", existing: existingNames)
            let match = uniqueName("MatchColumn", existing: existingNames)
            let expression = """
                let
                    \(existingColumns) = Table.ColumnNames(\(p)),
                    \(match) = List.First(List.Select(List.Transform(List.Numbers(1, List.Count(\(existingColumns)) + 1), each "Duplicate Match." & Text.From(_)), each not List.Contains(\(existingColumns), _)))
                in
                    Table.RemoveColumns(Table.NestedJoin(\(p), \(keys), \(duplicates), \(keys), \(match), JoinKind.Inner), {\(match)})
                """
            return [make("Kept Duplicates", expression)]
        case .keepTopRows(let n):
            return [make("Kept First Rows", "Table.FirstN(\(p),\(n))")]
        case .keepBottomRows(let n):
            return [make("Kept Last Rows", "Table.LastN(\(p),\(n))")]
        case .keepRowRange(let offset, let count):
            return [make("Kept Range of Rows", "Table.Range(\(p),\(offset),\(count))")]
        case .removeTopRows(let n):
            return [make("Removed Top Rows", "Table.Skip(\(p),\(n))")]
        case .removeBottomRows(let n):
            return [make("Removed Bottom Rows", "Table.RemoveLastN(\(p),\(n))")]
        case .removeAlternateRows(let offset, let remove, let keep):
            return [make("Removed Alternate Rows", "Table.AlternateRows(\(p),\(offset),\(remove),\(keep))")]
        case .removeBlankRows:
            let keepRow = #"(row) => List.Count(List.Select(Record.FieldNames(row), (field) => try (let value = Record.Field(row, field) in value <> null and value <> "") otherwise true)) > 0"#
            return [make("Removed Blank Rows", "Table.SelectRows(\(p), \(keepRow))")]
        case .keepErrorRows(let columns), .removeErrorRows(let columns):
            let keep = if case .keepErrorRows = command { true } else { false }
            let function = keep ? "Table.SelectRowsWithErrors" : "Table.RemoveRowsWithErrors"
            let arguments = columns.isEmpty ? p : "\(p), \(list(columns))"
            return [make(keep ? "Kept Errors" : "Removed Errors", "\(function)(\(arguments))")]
        case .replaceErrors(let replacements):
            let pairs = replacements.map { "{\(quote($0.column)), \($0.value.m)}" }
            return [make("Replaced Errors", "Table.ReplaceErrorValues(\(p), {\(pairs.joined(separator: ", "))})")]
        case .merge(let other, let leftKeys, let rightKeys, let kind, let newColumn, let fuzzy):
            if let fuzzy {
                let threshold = min(max(fuzzy.threshold.isFinite ? fuzzy.threshold : 0.8, 0.0), 1.0)
                let threshStr = MLiteral.number(threshold).m
                let opts = "[IgnoreCase=\(fuzzy.ignoreCase ? "true" : "false"), IgnoreSpace=\(fuzzy.matchByCombiningTextParts ? "true" : "false"), Threshold=\(threshStr)]"
                return [make("Merged Queries",
                             "Table.FuzzyNestedJoin(\(p), \(list(leftKeys)), \(MQuery.reference(to: other)), \(list(rightKeys)), \(quote(newColumn)), \(kind.rawValue), \(opts))")]
            }
            return [make("Merged Queries",
                         "Table.NestedJoin(\(p), \(list(leftKeys)), \(MQuery.reference(to: other)), \(list(rightKeys)), \(quote(newColumn)), \(kind.rawValue))")]
        case .expandColumn(let column, let names, let prefixed):
            let renamed = prefixed ? list(names.map { "\(column).\($0)" }) : list(names)
            return [make("Expanded \(column)", "Table.ExpandTableColumn(\(p), \(quote(column)), \(list(names)), \(renamed))")]
        case .expandRecord(let column, let fields, let prefixed):
            let renamed = prefixed ? list(fields.map { "\(column).\($0)" }) : list(fields)
            return [make("Expanded \(column)", "Table.ExpandRecordColumn(\(p), \(quote(column)), \(list(fields)), \(renamed))")]
        case .expandList(let column):
            return [make("Expanded \(column)", "Table.ExpandListColumn(\(p), \(quote(column)))")]
        case .append(let queries):
            let items = ([p] + queries.map { $0 == currentQuery ? p : MQuery.reference(to: $0) }).joined(separator: ", ")
            return [make("Appended Query", "Table.Combine({\(items)})")]
        case .groupBy(let keys, let aggregates):
            return [make("Grouped Rows", "Table.Group(\(p), \(list(keys)), {\(aggregates.map(\.m).joined(separator: ", "))})")]
        case .splitByRepeatedLengths(let column, let length, let into):
            return namedSplit("Split Column by Position", column: column,
                              splitter: "Splitter.SplitTextByRepeatedLengths(\(length))", into: into)
        case .extractText(let column, let kind, let newColumnName):
            if let colName = newColumnName {
                let expr = kind.transformExpression(fieldSelector(column))
                return [make("Inserted \(kind.defaultColumnName)", "Table.AddColumn(\(p), \(quote(colName)), each \(expr), \(kind.resultType))")]
            } else {
                let expr = kind.transformExpression("_")
                return [make(kind.stepName, "Table.TransformColumns(\(p), {{\(quote(column)), each \(expr), \(kind.resultType)}})")]
            }
        case .extractDate(let column, let kind, let newColumnName, let sourceType):
            let field = fieldSelector(column)
            switch kind {
            case .age:
                let nowExpr: String = switch sourceType {
                case .dateTimeZone: "DateTimeZone.LocalNow()"
                case .dateTime: "DateTime.LocalNow()"
                default: "Date.From(DateTime.LocalNow())"
                }
                if let colName = newColumnName {
                    return [make(kind.addStepName, "Table.AddColumn(\(p), \(quote(colName)), each \(nowExpr) - \(field), type duration)")]
                } else {
                    return [make(kind.stepName, "Table.TransformColumns(\(p),{{\(quote(column)), each \(nowExpr) - _, type duration}})")]
                }
            case .dateOnly:
                if let colName = newColumnName {
                    return [make(kind.addStepName, "Table.AddColumn(\(p), \(quote(colName)), each DateTime.Date(\(field)), type date)")]
                } else if sourceType == .date {
                    return [make(kind.stepName, "Table.TransformColumns(\(p),{})")]
                } else {
                    return [make(kind.stepName, "Table.TransformColumns(\(p),{{\(quote(column)), DateTime.Date, type date}})")]
                }
            case .parse:
                if let colName = newColumnName {
                    return [make(kind.addStepName, "Table.AddColumn(\(p), \(quote(colName)), each Date.From(DateTimeZone.From(\(field))), type date)")]
                } else {
                    return [make(kind.stepName, "Table.TransformColumns(\(p),{{\(quote(column)), each Date.From(DateTimeZone.From(_)), type date}})")]
                }
            default:
                if let colName = newColumnName {
                    return [make(kind.addStepName, "Table.AddColumn(\(p), \(quote(colName)), each \(kind.functionName)(\(field)), \(kind.resultType))")]
                } else {
                    return [make(kind.stepName, "Table.TransformColumns(\(p),{{\(quote(column)), \(kind.functionName), \(kind.resultType)}})")]
                }
            }
        case .conditionalColumn(let name, let clauses, let otherwise):
            guard !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, !clauses.isEmpty else { return [] }
            var parts: [String] = []
            for (index, clause) in clauses.enumerated() {
                let cond = conditionalPredicate(clause)
                let prefix = index == 0 ? "if" : "else if"
                parts.append("\(prefix) \(cond) then \(clause.result.m)")
            }
            parts.append("else \(otherwise.m)")
            let body = parts.joined(separator: " ")
            return [make("Added Conditional Column", "Table.AddColumn(\(p), \(quote(name)), each \(body))")]
        case .invokeFunction(let name, let function, let arguments):
            guard !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  !function.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return [] }
            let fnRef = MQuery.reference(to: function)
            let argList = arguments.map(\.value.m).joined(separator: ", ")
            return [make("Invoked Custom Function", "Table.AddColumn(\(p), \(quote(name)), each \(fnRef)(\(argList)))")]

        // MARK: Phase K Đợt 2 (K3 + K4)

        case .transpose:
            return [make("Transposed Table", "Table.Transpose(\(p))")]
        case .countRows:
            return [make("Counted Rows", "Table.RowCount(\(p))")]
        case .detectType(let changes):
            guard !changes.isEmpty else { return [] }
            return [make("Changed Type", "Table.TransformColumnTypes(\(p),\(typePairs(changes)))")]
        case .mergeColumns(let columns, let separator, let outputName, let nonTextColumns, let keepSourceColumns):
            guard columns.count >= 2, !outputName.isEmpty else { return [] }
            let nonTextSet = Set(nonTextColumns)
            if keepSourceColumns {
                let items = columns.map { col -> String in
                    let sel = fieldSelector(col)
                    return nonTextSet.contains(col) ? "Text.From(\(sel), \"en-US\")" : sel
                }.joined(separator: ", ")
                return [make("Inserted Merged Column",
                             "Table.AddColumn(\(p), \(quote(outputName)), each Text.Combine({\(items)}, \(quote(separator))), type text)")]
            } else {
                let sourceExpr: String
                if !nonTextColumns.isEmpty {
                    let coercePairs = nonTextColumns.map { "{\(quote($0)), type text}" }.joined(separator: ", ")
                    sourceExpr = "Table.TransformColumnTypes(\(p), {\(coercePairs)}, \"en-US\")"
                } else {
                    sourceExpr = p
                }
                return [make("Merged Columns",
                             "Table.CombineColumns(\(sourceExpr),\(list(columns)),Combiner.CombineTextByDelimiter(\(quote(separator)), QuoteStyle.None),\(quote(outputName)))")]
            }
        case .parse(let columns, let kind, let output):
            guard !columns.isEmpty else { return [] }
            switch output {
            case .replace:
                let pairs = columns.map { "{\(quote($0)), \(kind.functionName)}" }.joined(separator: ", ")
                return [make(kind.transformStepName, "Table.TransformColumns(\(p),{\(pairs)})")]
            case .add(let name):
                guard let col = columns.first, !name.isEmpty else { return [] }
                return [make(kind.addStepName, "Table.AddColumn(\(p), \(quote(name)), each \(kind.functionName)(\(fieldSelector(col))))")]
            }
        case .addPrefix(let column, let prefix, let isParameter, let output):
            let rhs = isParameter ? MQuery.reference(to: prefix) : quote(prefix)
            switch output {
            case .replace:
                return [make("Added Prefix", "Table.TransformColumns(\(p), {{\(quote(column)), each \(rhs) & _, type text}})")]
            case .add(let name):
                guard !name.isEmpty else { return [] }
                return [make("Inserted Prefix", "Table.AddColumn(\(p), \(quote(name)), each \(rhs) & \(fieldSelector(column)), type text)")]
            }
        case .addSuffix(let column, let suffix, let isParameter, let output):
            let rhs = isParameter ? MQuery.reference(to: suffix) : quote(suffix)
            switch output {
            case .replace:
                return [make("Added Suffix", "Table.TransformColumns(\(p), {{\(quote(column)), each _ & \(rhs), type text}})")]
            case .add(let name):
                guard !name.isEmpty else { return [] }
                return [make("Inserted Suffix", "Table.AddColumn(\(p), \(quote(name)), each \(fieldSelector(column)) & \(rhs), type text)")]
            }
        case .numberStatistic(let columns, let statistic, let output):
            switch output {
            case .replace:
                guard let col = columns.first else { return [] }
                let expr = statistic.mExpression(target: "\(p)\(fieldSelector(col))")
                return [make(statistic.transformStepName, expr)]
            case .add(let name):
                guard columns.count >= 2, !name.isEmpty else { return [] }
                let listExpr = "{\(columns.map(fieldSelector).joined(separator: ", "))}"
                let expr = statistic.mExpression(target: listExpr)
                return [make(statistic.addStepName, "Table.AddColumn(\(p), \(quote(name)), each \(expr), \(statistic.resultType))")]
            }
        case .numberArithmetic(let column, let operation, let operands, let output):
            guard !operands.isEmpty else { return [] }
            switch output {
            case .replace:
                guard operands.count == 1 else { return [] }
                let rhs = operands[0].m
                let body = operation.binaryExpression(lhs: "_", rhs: rhs)
                return [make(operation.transformStepName,
                             "Table.TransformColumns(\(p), {{\(quote(column)), each \(body), \(operation.resultType)}})")]
            case .add(let name):
                guard !name.isEmpty else { return [] }
                let lhs = fieldSelector(column)
                let body: String
                if operands.count >= 2 && (operation == .add || operation == .multiply) {
                    let allTerms = ([lhs] + operands.map(\.m)).joined(separator: ", ")
                    body = operation == .add ? "List.Sum({\(allTerms)})" : "List.Product({\(allTerms)})"
                } else {
                    guard operands.count == 1 else { return [] }
                    body = operation.binaryExpression(lhs: lhs, rhs: operands[0].m)
                }
                return [make(operation.addStepName,
                             "Table.AddColumn(\(p), \(quote(name)), each \(body), \(operation.resultType))")]
            }
        case .numberUnary(let columns, let operation, let output):
            guard !columns.isEmpty else { return [] }
            switch output {
            case .replace:
                let arg = operation.transformArg()
                let pairs = columns.map { "{\(quote($0)), \(arg), \(operation.resultType)}" }.joined(separator: ", ")
                return [make(operation.transformStepName, "Table.TransformColumns(\(p),{\(pairs)})")]
            case .add(let name):
                guard let col = columns.first, !name.isEmpty else { return [] }
                let body = operation.addBody(field: fieldSelector(col))
                return [make(operation.addStepName, "Table.AddColumn(\(p), \(quote(name)), each \(body), \(operation.resultType))")]
            }
        case .dateExtremum(let column, let kind, let output), .timeExtremum(let column, let kind, let output):
            switch output {
            case .replace:
                return [make(kind.stepName, "\(kind.listFunction)(\(p)\(fieldSelector(column)))")]
            case .add:
                return []
            }
        case .extractTime(let column, let kind, let output, let sourceType):
            let field = fieldSelector(column)
            switch output {
            case .replace:
                switch kind {
                case .timeOnly:
                    if sourceType == .time {
                        return [make(kind.transformStepName, "Table.TransformColumns(\(p),{})")]
                    }
                    return [make(kind.transformStepName, "Table.TransformColumns(\(p),{{\(quote(column)), DateTime.Time, type time}})")]
                case .parse:
                    return [make(kind.transformStepName, "Table.TransformColumns(\(p),{{\(quote(column)), each Time.From(DateTimeZone.From(_)), type time}})")]
                default:
                    return [make(kind.transformStepName, "Table.TransformColumns(\(p),{{\(quote(column)), \(kind.functionName), \(kind.resultType)}})")]
                }
            case .add(let name):
                guard !name.isEmpty else { return [] }
                let body = kind == .parse ? "Time.From(DateTimeZone.From(\(field)))" : "\(kind.functionName)(\(field))"
                return [make(kind.addStepName, "Table.AddColumn(\(p), \(quote(name)), each \(body), \(kind.resultType))")]
            }
        case .extractDuration(let column, let kind, let output):
            let field = fieldSelector(column)
            switch output {
            case .replace:
                if kind == .totalYears {
                    return [make(kind.transformStepName, "Table.TransformColumns(\(p),{{\(quote(column)), each Duration.TotalDays(_) / 365, type number}})")]
                }
                return [make(kind.transformStepName, "Table.TransformColumns(\(p),{{\(quote(column)), \(kind.functionName), \(kind.resultType)}})")]
            case .add(let name):
                guard !name.isEmpty else { return [] }
                let body = kind == .totalYears ? "Duration.TotalDays(\(field)) / 365" : "\(kind.functionName)(\(field))"
                return [make(kind.addStepName, "Table.AddColumn(\(p), \(quote(name)), each \(body), \(kind.resultType))")]
            }
        case .scaleDuration(let column, let operation, let factor, let factorParameter, let output):
            let factorM = factorParameter.map { MQuery.reference(to: $0) } ?? MLiteral.number(factor).m
            switch output {
            case .replace:
                return [make(operation.transformStepName,
                             "Table.TransformColumns(\(p), {{\(quote(column)), each _ \(operation.opSymbol) \(factorM), type duration}})")]
            case .add(let name):
                guard !name.isEmpty else { return [] }
                return [make(operation.addStepName,
                             "Table.AddColumn(\(p), \(quote(name)), each \(fieldSelector(column)) \(operation.opSymbol) \(factorM), type duration)")]
            }
        case .durationStatistic(let column, let statistic):
            return [make(statistic.stepName, "\(statistic.listFunction)(\(p)\(fieldSelector(column)))")]
        case .combineDateAndTime(let dateColumn, let timeColumn, let output, let outputName):
            switch output {
            case .replace:
                guard !outputName.isEmpty else { return [] }
                return [make("Merged Date and Time",
                             "Table.CombineColumns(\(p),{\(quote(dateColumn)), \(quote(timeColumn))},(columns) => List.First(columns) & List.Last(columns),\(quote(outputName)))")]
            case .add(let name):
                guard !name.isEmpty else { return [] }
                return [make("Inserted Merged Date and Time",
                             "Table.AddColumn(\(p), \(quote(name)), each \(fieldSelector(dateColumn)) & \(fieldSelector(timeColumn)), type datetime)")]
            }
        case .subtractTemporal(let leftColumn, let rightColumn, let kind, let outputName):
            guard !outputName.isEmpty else { return [] }
            return [make(kind.addStepName,
                         "Table.AddColumn(\(p), \(quote(outputName)), each \(fieldSelector(leftColumn)) - \(fieldSelector(rightColumn)), type duration)")]
        case .runPythonScript(let script):
            return [make("Run Python script", "Python.Execute(\(quote(script)), [dataset = \(p)])")]
        case .runRScript(let script):
            return [make("Run R script", "R.Execute(\(quote(script)), [dataset = \(p)])")]
        }
    }

    static func typeExprM(_ expr: MTypeExpr) -> String {
        switch expr {
        case .primitive(let name): name
        case .nullable(let inner): "nullable \(typeExprM(inner))"
        case .list(let item): "{\(typeExprM(item))}"
        case .record(let fields):
            "[" + fields.map { f in
                let name = MQuery.reference(to: f.name)
                return f.type.map { "\(name)=\(typeExprM($0))" } ?? name
            }.joined(separator: ", ") + "]"
        case .table(let fields):
            "table [" + fields.map { f in
                let name = MQuery.reference(to: f.name)
                return f.type.map { "\(name)=\(typeExprM($0))" } ?? name
            }.joined(separator: ", ") + "]"
        case .function: "function"
        }
    }

    private static func conditionalPredicate(_ clause: ConditionalClause) -> String {
        let field = fieldSelector(clause.column)
        let rhs = clause.compareTo.m
        switch clause.op {
        case .equals: return "\(field) = \(rhs)"
        case .notEquals: return "\(field) <> \(rhs)"
        case .greaterThan: return "\(field) > \(rhs)"
        case .greaterThanOrEqual: return "\(field) >= \(rhs)"
        case .lessThan: return "\(field) < \(rhs)"
        case .lessThanOrEqual: return "\(field) <= \(rhs)"
        case .beginsWith: return "Text.StartsWith(\(field), \(rhs))"
        case .notBeginsWith: return "not Text.StartsWith(\(field), \(rhs))"
        case .endsWith: return "Text.EndsWith(\(field), \(rhs))"
        case .notEndsWith: return "not Text.EndsWith(\(field), \(rhs))"
        case .contains: return "Text.Contains(\(field), \(rhs))"
        case .notContains: return "not Text.Contains(\(field), \(rhs))"
        default: return "\(field) = \(rhs)"
        }
    }

    /// Điều kiện (chưa kèm ngoặc) của lệnh lọc theo danh sách giá trị; `nil` cho lệnh khác hoặc danh sách rỗng.
    public static func valueCondition(for command: StepCommand) -> String? {
        let column: String, values: [MLiteral], comparison: String, join: String
        switch command {
        case .filterEquals(let name, let listed): (column, values, comparison, join) = (name, listed, "=", " or ")
        case .excludeValues(let name, let listed): (column, values, comparison, join) = (name, listed, "<>", " and ")
        default: return nil
        }
        guard !values.isEmpty else { return nil }
        let field = fieldSelector(column)
        return values.map { "\(field) \(comparison) \($0.m)" }.joined(separator: join)
    }

    /// Cách viết tên trường trong M theo luật đo trên Desktop 2.160 (docs/phase-k-evidence/dot1/lead/desktop/ten-cot.tsv): `[tên]` khi
    /// tên chỉ gồm chữ, chữ số, `_`, khoảng trắng ở giữa và dấu chấm nằm giữa hai phần tên; còn lại `[#"…"]`, luôn hợp lệ. Desktop
    /// từ chối `[a.]`, `[a..b]` hay `[Amount (USD)]`, và một truy vấn như vậy làm cả tệp PBIX không mở được.
    public static func fieldSelector(_ column: String) -> String {
        let scalars = column.unicodeScalars
        let compact = column.filter { $0 != " " }
        let isName = scalars.first != " " && scalars.last != " " && scalars.allSatisfy { scalar in
            switch scalar.properties.generalCategory {
            case .uppercaseLetter, .lowercaseLetter, .titlecaseLetter, .modifierLetter, .otherLetter, .letterNumber: true
            default: (48...57).contains(scalar.value) || scalar == "_" || scalar == "." || scalar == " "
            }
        }
        let dotsAreInside = !compact.hasPrefix(".") && !compact.hasSuffix(".") && !compact.contains("..")
        let plain = "[\(column)]"
        // Bộ đọc M của BI Pro cũng phải đọc ra đúng tên (ví dụ `0x` bị hiểu là số thập lục phân).
        if isName, dotsAreInside, case .fieldAccess(_, column, _)? = try? MParser.parse(plain) { return plain }
        return "[#\(quote(column))]"
    }

    private static func filterPredicate(_ clause: FilterClause, column: String) -> String {
        let field = fieldSelector(column)
        let value = clause.value.m
        switch clause.op {
        case .equals: return "\(field) = \(value)"
        case .notEquals: return "\(field) <> \(value)"
        case .greaterThan: return "\(field) > \(value)"
        case .greaterThanOrEqual: return "\(field) >= \(value)"
        case .lessThan: return "\(field) < \(value)"
        case .lessThanOrEqual: return "\(field) <= \(value)"
        case .beginsWith: return "Text.StartsWith(\(field), \(value))"
        case .notBeginsWith: return "not Text.StartsWith(\(field), \(value))"
        case .endsWith: return "Text.EndsWith(\(field), \(value))"
        case .notEndsWith: return "not Text.EndsWith(\(field), \(value))"
        case .contains: return "Text.Contains(\(field), \(value))"
        case .notContains: return "not Text.Contains(\(field), \(value))"
        case .isInNext, .isInPrevious:
            return "\(clause.unit.namespace).IsIn\(clause.op == .isInNext ? "Next" : "Previous")N\(clause.unit.mName)s(\(field), \(value))"
        // Bốn toán tử sớm nhất, muộn nhất cần biến khai ở bước; `filterRows` viết riêng.
        case .isEarliest, .isLatest, .isNotEarliest, .isNotLatest: return "\(field) = \(value)"
        case .isInYear, .isInQuarter, .isInMonth, .isInWeek, .isInDay, .isInHour, .isInMinute, .isInSecond:
            let unit = clause.op.periodUnit ?? .day
            func relative(_ prefix: String) -> String { "\(unit.namespace).IsIn\(prefix)\(unit.mName)(\(field))" }
            switch clause.period {
            case .previous: return relative("Previous")
            case .current: return relative("Current")
            case .next: return relative("Next")
            case .yearToDate: return "Date.IsInYearToDate(\(field))"
            case .number(let number): return "\(unit == .quarter ? "Date.QuarterOfYear" : "Date.Month")(\(field)) = \(number)"
            }
        }
    }

    /// `base`, rồi `base1`, `base2`… cho đến khi không trùng (như "Changed Type1" của Desktop).
    public static func uniqueName(_ base: String, existing: Set<String>) -> String {
        guard existing.contains(base) else { return base }
        var n = 1
        while existing.contains("\(base)\(n)") { n += 1 }
        return "\(base)\(n)"
    }

    /// Chuỗi M: `"` nhân đôi, xuống dòng/tab dùng `#(lf)`, `#(cr)`, `#(tab)`.
    public static func quote(_ s: String) -> String {
        var out = "\""
        let scalars = s.unicodeScalars
        for index in scalars.indices {
            let c = scalars[index]
            switch c {
            case "\"": out += "\"\""
            case "\n": out += "#(lf)"
            case "\r": out += "#(cr)"
            case "\t": out += "#(tab)"
            case "#":
                let next = scalars.index(after: index)
                out += next != scalars.endIndex && scalars[next] == "(" ? "#(#)" : "#"
            default: out.unicodeScalars.append(c)
            }
        }
        return out + "\""
    }

    public static func splitColumnNames(for column: String, count: Int, existing: [String]) -> [String] {
        guard count > 0 else { return [] }
        let used = Set(existing)
        var suffix = 1
        return (0..<count).map { _ in
            while used.contains("\(column).\(suffix)") { suffix += 1 }
            defer { suffix += 1 }
            return "\(column).\(suffix)"
        }
    }

    private static func typePairs(_ changes: [ColumnTypeChange]) -> String {
        "{" + changes.map { "{\(quote($0.column)), \($0.type.m)}" }.joined(separator: ", ") + "}"
    }
}
