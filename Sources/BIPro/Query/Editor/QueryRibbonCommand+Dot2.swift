// Phase K Đợt 2 (K3 + K4): nhãn song ngữ, điều kiện bật/mờ và sinh StepCommand cho toàn bộ 26 nút Ribbon và menu con.
// Luật bật/mờ và thứ tự khớp Power BI Desktop 2.160 (docs/phase-k-evidence/dot2/QUAN-SAT.md + REA).

import ColumnStore
import Foundation
import MEngine

extension QueryRibbonCommand {
    /// Một số lệnh Add Column (Standard, Power) mở hộp thoại khi chọn 1 cột số, nhưng chạy thẳng khi chọn 2+ cột số.
    func requiresDialog(context: QueryRibbonContext) -> Bool {
        if needsParameters { return true }
        switch self {
        case .addStdAdd, .addStdMultiply, .addStdSubtract, .addStdDivide, .addStdIntDivide,
             .addStdModulo, .addStdPercentage, .addStdPercentOf, .addSciPower:
            return context.selectedColumns.count == 1
        default:
            return false
        }
    }

    var dot2NumericDialogKind: NumericDialogKind? {
        switch self {
        case .stdAdd, .addStdAdd: .arithmetic(.add)
        case .stdMultiply, .addStdMultiply: .arithmetic(.multiply)
        case .stdSubtract, .addStdSubtract: .arithmetic(.subtract)
        case .stdDivide, .addStdDivide: .arithmetic(.divide)
        case .stdIntDivide, .addStdIntDivide: .arithmetic(.integerDivide)
        case .stdModulo, .addStdModulo: .arithmetic(.modulo)
        case .stdPercentage, .addStdPercentage: .arithmetic(.percentage)
        case .stdPercentOf, .addStdPercentOf: .arithmetic(.percentOf)
        case .sciPower, .addSciPower: .power
        case .roundDigits, .addRoundDigits: .round
        case .durMultiply, .addDurMultiply: .durationScale(.multiply)
        case .durDivide, .addDurDivide: .durationScale(.divide)
        default: nil
        }
    }

    var isDot2AddColumn: Bool {
        rawValue.hasPrefix("add")
    }

    func dot2LocalizedTitle(language: ResolvedLanguage) -> String {
        let en = language == .en
        switch self {
        case .transpose: return en ? "Transpose" : "Hoán vị"
        case .countRows: return en ? "Count Rows" : "Đếm dòng"
        case .convertToList: return en ? "Convert to List" : "Chuyển thành danh sách"
        case .mergeColumns, .addMergeColumns: return en ? "Merge Columns" : "Gộp cột"
        case .parseXML, .addParseXML: return "XML"
        case .parseJSON, .addParseJSON: return "JSON"
        case .formatAddPrefix, .addFormatAddPrefix: return en ? "Add Prefix" : "Thêm tiền tố"
        case .formatAddSuffix, .addFormatAddSuffix: return en ? "Add Suffix" : "Thêm hậu tố"
        case .addFormatLowercase: return en ? "lowercase" : "chữ thường"
        case .addFormatUppercase: return en ? "UPPERCASE" : "CHỮ HOA"
        case .addFormatCapitalizeEachWord: return en ? "Capitalize Each Word" : "Viết Hoa Mỗi Từ"
        case .addFormatTrim: return en ? "Trim" : "Cắt khoảng trắng"
        case .addFormatClean: return en ? "Clean" : "Làm sạch"
        case .addIndexColumnCustom: return en ? "Custom" : "Tuỳ chỉnh"

        case .statSum, .addStatSum, .durSum: return en ? "Sum" : "Tổng"
        case .statMin, .addStatMin, .durMin: return en ? "Minimum" : "Nhỏ nhất"
        case .statMax, .addStatMax, .durMax: return en ? "Maximum" : "Lớn nhất"
        case .statMedian, .addStatMedian, .durMedian: return en ? "Median" : "Trung vị"
        case .statAverage, .addStatAverage, .durAverage: return en ? "Average" : "Trung bình"
        case .statStdDev, .addStatStdDev: return en ? "Standard Deviation" : "Độ lệch chuẩn"
        case .statCount, .addStatCount: return en ? "Count Values" : "Đếm giá trị"
        case .statCountDistinct, .addStatCountDistinct: return en ? "Count Distinct Values" : "Đếm giá trị phân biệt"

        case .stdAdd, .addStdAdd: return en ? "Add" : "Cộng"
        case .stdMultiply, .addStdMultiply, .durMultiply, .addDurMultiply: return en ? "Multiply" : "Nhân"
        case .stdSubtract, .addStdSubtract: return en ? "Subtract" : "Trừ"
        case .stdDivide, .addStdDivide, .durDivide, .addDurDivide: return en ? "Divide" : "Chia"
        case .stdIntDivide, .addStdIntDivide: return en ? "Integer-Divide" : "Chia lấy nguyên"
        case .stdModulo, .addStdModulo: return en ? "Modulo" : "Chia lấy dư"
        case .stdPercentage, .addStdPercentage: return en ? "Percentage" : "Phần trăm"
        case .stdPercentOf, .addStdPercentOf: return en ? "Percent Of" : "Phần trăm của"

        case .sciAbs, .addSciAbs: return en ? "Absolute Value" : "Giá trị tuyệt đối"
        case .sciSqrt, .addSciSqrt: return en ? "Square Root" : "Căn bậc hai"
        case .sciSquare, .addSciSquare: return en ? "Square" : "Bình phương"
        case .sciCube, .addSciCube: return en ? "Cube" : "Lập phương"
        case .sciPower, .addSciPower: return en ? "Power" : "Luỹ thừa"
        case .sciExp, .addSciExp: return en ? "Exponent" : "Hàm mũ (e^x)"
        case .sciLog10, .addSciLog10: return en ? "Base-10" : "Logarit cơ số 10"
        case .sciLn, .addSciLn: return en ? "Natural" : "Logarit tự nhiên"
        case .sciFactorial, .addSciFactorial: return en ? "Factorial" : "Giai thừa"

        case .trigSin, .addTrigSin: return en ? "Sine" : "Sin"
        case .trigCos, .addTrigCos: return en ? "Cosine" : "Cos"
        case .trigTan, .addTrigTan: return en ? "Tangent" : "Tan"
        case .trigAsin, .addTrigAsin: return en ? "Arcsine" : "Arcsin"
        case .trigAcos, .addTrigAcos: return en ? "Arccosine" : "Arccos"
        case .trigAtan, .addTrigAtan: return en ? "Arctangent" : "Arctan"

        case .roundUp, .addRoundUp: return en ? "Round Up" : "Làm tròn lên"
        case .roundDown, .addRoundDown: return en ? "Round Down" : "Làm tròn xuống"
        case .roundDigits, .addRoundDigits: return en ? "Round" : "Làm tròn"

        case .infoIsEven, .addInfoIsEven: return en ? "Is Even" : "Là số chẵn"
        case .infoIsOdd, .addInfoIsOdd: return en ? "Is Odd" : "Là số lẻ"
        case .infoSign, .addInfoSign: return en ? "Sign" : "Dấu (Sign)"

        case .dateAge, .addDateAge: return en ? "Age" : "Tuổi (Age)"
        case .dateOnly, .addDateOnly: return en ? "Date Only" : "Chỉ lấy ngày"
        case .dateParse, .addDateParse, .timeParse, .addTimeParse: return en ? "Parse" : "Phân tích (Parse)"
        case .dateCombineDateTime, .addDateCombineDateTime, .timeCombineDateTime, .addTimeCombineDateTime:
            return en ? "Combine Date and Time" : "Gộp ngày và giờ"
        case .addDateSubtractDays: return en ? "Subtract Days" : "Trừ số ngày"
        case .addTimeSubtract, .addDurSubtract: return en ? "Subtract" : "Trừ"
        case .dateStartOfYear, .addDateStartOfYear: return en ? "Start of Year" : "Đầu năm"
        case .dateEndOfYear, .addDateEndOfYear: return en ? "End of Year" : "Cuối năm"
        case .dateDaysInMonth, .addDateDaysInMonth: return en ? "Days in Month" : "Số ngày trong tháng"
        case .dateStartOfQuarter, .addDateStartOfQuarter: return en ? "Start of Quarter" : "Đầu quý"
        case .dateEndOfQuarter, .addDateEndOfQuarter: return en ? "End of Quarter" : "Cuối quý"
        case .dateWeekOfYear, .addDateWeekOfYear: return en ? "Week of Year" : "Tuần trong năm"
        case .dateWeekOfMonth, .addDateWeekOfMonth: return en ? "Week of Month" : "Tuần trong tháng"
        case .dateStartOfWeek, .addDateStartOfWeek: return en ? "Start of Week" : "Đầu tuần"
        case .dateEndOfWeek, .addDateEndOfWeek: return en ? "End of Week" : "Cuối tuần"
        case .dateDayOfWeek, .addDateDayOfWeek: return en ? "Day of Week" : "Ngày trong tuần"
        case .dateDayOfYear, .addDateDayOfYear: return en ? "Day of Year" : "Ngày trong năm"
        case .dateStartOfDay, .addDateStartOfDay: return en ? "Start of Day" : "Đầu ngày"
        case .dateEndOfDay, .addDateEndOfDay: return en ? "End of Day" : "Cuối ngày"
        case .dateEarliest, .timeEarliest: return en ? "Earliest" : "Sớm nhất"
        case .dateLatest, .timeLatest: return en ? "Latest" : "Muộn nhất"

        case .timeOnly, .addTimeOnly: return en ? "Time Only" : "Chỉ lấy giờ"
        case .timeLocal, .addTimeLocal: return en ? "Local Time" : "Giờ địa phương"
        case .timeHour, .addTimeHour: return en ? "Hour" : "Giờ"
        case .timeStartOfHour, .addTimeStartOfHour: return en ? "Start of Hour" : "Đầu giờ"
        case .timeEndOfHour, .addTimeEndOfHour: return en ? "End of Hour" : "Cuối giờ"
        case .timeMinute, .addTimeMinute: return en ? "Minute" : "Phút"
        case .timeSecond, .addTimeSecond: return en ? "Second" : "Giây"

        case .durDays, .addDurDays: return en ? "Days" : "Ngày"
        case .durHours, .addDurHours: return en ? "Hours" : "Giờ"
        case .durMinutes, .addDurMinutes: return en ? "Minutes" : "Phút"
        case .durSeconds, .addDurSeconds: return en ? "Seconds" : "Giây"
        case .durTotalYears, .addDurTotalYears: return en ? "Total Years" : "Tổng số năm"
        case .durTotalDays, .addDurTotalDays: return en ? "Total Days" : "Tổng số ngày"
        case .durTotalHours, .addDurTotalHours: return en ? "Total Hours" : "Tổng số giờ"
        case .durTotalMinutes, .addDurTotalMinutes: return en ? "Total Minutes" : "Tổng số phút"
        case .durTotalSeconds, .addDurTotalSeconds: return en ? "Total Seconds" : "Tổng số giây"

        default: return rawValue
        }
    }

    var dot2Tab: QueryRibbonTab {
        isDot2AddColumn ? .addColumn : .transform
    }

    var dot2Symbol: String {
        switch self {
        case .transpose: "arrow.triangle.swap"
        case .countRows: "number.square"
        case .convertToList: "list.bullet"
        case .mergeColumns, .addMergeColumns: "arrow.triangle.merge"
        case .parseXML, .parseJSON, .addParseXML, .addParseJSON: "textformat.abc"
        case .formatAddPrefix, .formatAddSuffix, .addFormatLowercase, .addFormatUppercase,
             .addFormatCapitalizeEachWord, .addFormatTrim, .addFormatClean, .addFormatAddPrefix, .addFormatAddSuffix: "textformat"
        case .addIndexColumnCustom: "list.number"
        case .statSum, .statMin, .statMax, .statMedian, .statAverage, .statStdDev, .statCount, .statCountDistinct,
             .addStatSum, .addStatMin, .addStatMax, .addStatMedian, .addStatAverage, .addStatStdDev, .addStatCount, .addStatCountDistinct: "sum"
        case .stdAdd, .stdMultiply, .stdSubtract, .stdDivide, .stdIntDivide, .stdModulo, .stdPercentage, .stdPercentOf,
             .addStdAdd, .addStdMultiply, .addStdSubtract, .addStdDivide, .addStdIntDivide, .addStdModulo, .addStdPercentage, .addStdPercentOf: "plus.forwardslash.minus"
        case .sciAbs, .sciSqrt, .sciSquare, .sciCube, .sciPower, .sciExp, .sciLog10, .sciLn, .sciFactorial,
             .addSciAbs, .addSciSqrt, .addSciSquare, .addSciCube, .addSciPower, .addSciExp, .addSciLog10, .addSciLn, .addSciFactorial: "function"
        case .trigSin, .trigCos, .trigTan, .trigAsin, .trigAcos, .trigAtan,
             .addTrigSin, .addTrigCos, .addTrigTan, .addTrigAsin, .addTrigAcos, .addTrigAtan: "triangle"
        case .roundUp, .roundDown, .roundDigits, .addRoundUp, .addRoundDown, .addRoundDigits: "circle.dashed"
        case .infoIsEven, .infoIsOdd, .infoSign, .addInfoIsEven, .addInfoIsOdd, .addInfoSign: "info.circle"
        case .timeOnly, .timeLocal, .timeParse, .timeCombineDateTime, .timeHour, .timeStartOfHour, .timeEndOfHour, .timeMinute, .timeSecond, .timeEarliest, .timeLatest,
             .addTimeOnly, .addTimeLocal, .addTimeParse, .addTimeCombineDateTime, .addTimeSubtract, .addTimeHour, .addTimeStartOfHour, .addTimeEndOfHour, .addTimeMinute, .addTimeSecond: "clock"
        case .durDays, .durHours, .durMinutes, .durSeconds, .durTotalYears, .durTotalDays, .durTotalHours, .durTotalMinutes, .durTotalSeconds,
             .durMultiply, .durDivide, .durSum, .durMin, .durMax, .durMedian, .durAverage,
             .addDurDays, .addDurHours, .addDurMinutes, .addDurSeconds, .addDurTotalYears, .addDurTotalDays, .addDurTotalHours, .addDurTotalMinutes, .addDurTotalSeconds,
             .addDurMultiply, .addDurDivide, .addDurSubtract: "stopwatch"
        default: "calendar"
        }
    }

    /// Kiểm tra điều kiện bật cho lệnh cần hộp thoại (`needsParameters == true`).
    func dot2IsEnabled(context: QueryRibbonContext) -> Bool {
        let cols = context.selectedColumns
        switch self {
        case .mergeColumns, .addMergeColumns:
            return cols.count >= 2
        case .formatAddPrefix, .formatAddSuffix, .addFormatAddPrefix, .addFormatAddSuffix:
            return cols.count == 1 && context.isPlainText(cols[0])
        case .addIndexColumnCustom:
            return !context.allColumns.isEmpty
        case .stdAdd, .stdMultiply, .stdSubtract, .stdDivide, .stdIntDivide, .stdModulo, .stdPercentage, .stdPercentOf:
            return cols.count == 1 && context.allNumbers(cols)
        case .sciPower, .roundDigits:
            return !cols.isEmpty && context.allNumbers(cols)
        case .addRoundDigits:
            return cols.count == 1 && context.allNumbers(cols)
        case .durMultiply, .durDivide, .addDurMultiply, .addDurDivide:
            return cols.count == 1 && context.isDuration(cols[0])
        default:
            return true
        }
    }

    /// Kiểm tra bật cho lệnh Add Column đa chế độ (1 cột số → mở hộp thoại; 2+ cột số → chạy trực tiếp).
    func dot2DirectIsEnabled(context: QueryRibbonContext) -> Bool? {
        let cols = context.selectedColumns
        switch self {
        case .addStdAdd, .addStdMultiply:
            return !cols.isEmpty && context.allNumbers(cols)
        case .addStdSubtract, .addStdDivide, .addStdIntDivide, .addStdModulo, .addStdPercentOf:
            return (cols.count == 1 || cols.count == 2) && context.allNumbers(cols)
        case .addStdPercentage:
            return cols.count == 1 && context.allNumbers(cols)
        case .addSciPower:
            return (cols.count == 1 || cols.count == 2) && context.allNumbers(cols)
        default:
            return nil
        }
    }

    func dot2StepCommand(context: QueryRibbonContext) -> StepCommand? {
        let cols = context.selectedColumns
        switch self {
        // MARK: K3
        case .transpose:
            return context.allColumns.isEmpty ? nil : .transpose
        case .countRows:
            return context.allColumns.isEmpty ? nil : .countRows
        case .convertToList:
            guard cols.count == 1 else { return nil }
            return .drillDown(column: cols[0], row: nil)
        case .parseXML, .parseJSON:
            guard !cols.isEmpty, cols.allSatisfy({ context.isPlainText($0) }) else { return nil }
            return .parse(columns: cols, kind: self == .parseXML ? .xml : .json, output: .replace)
        case .addParseXML, .addParseJSON:
            guard cols.count == 1, context.isPlainText(cols[0]) else { return nil }
            let kind: ColumnParseKind = self == .addParseXML ? .xml : .json
            let name = PQColumnNaming.unique(kind.defaultColumnName, existing: context.allColumns)
            return .parse(columns: cols, kind: kind, output: .add(name: name))
        case .addFormatLowercase, .addFormatUppercase, .addFormatCapitalizeEachWord, .addFormatTrim, .addFormatClean:
            guard cols.count == 1, context.isPlainText(cols[0]) else { return nil }
            let fmt: TextFormat = switch self {
            case .addFormatLowercase: .lowercase
            case .addFormatUppercase: .uppercase
            case .addFormatCapitalizeEachWord: .capitalizeEachWord
            case .addFormatTrim: .trim
            default: .clean
            }
            let name = PQColumnNaming.unique(fmt.defaultColumnName, existing: context.allColumns)
            return .format(fmt, columns: cols, output: .add(name: name))

        // MARK: K4-02 Statistics
        case .statSum, .statMin, .statMax, .statMedian, .statAverage, .statStdDev, .statCount, .statCountDistinct:
            guard cols.count == 1, context.allNumbers(cols) else { return nil }
            return .numberStatistic(columns: cols, statistic: statisticKind, output: .replace)
        case .addStatSum, .addStatMin, .addStatMax, .addStatMedian, .addStatAverage, .addStatStdDev, .addStatCount, .addStatCountDistinct:
            guard cols.count >= 2 else { return nil }
            let stat = statisticKind
            if stat != .count && stat != .countDistinct && !context.allNumbers(cols) { return nil }
            let name = PQColumnNaming.unique(stat.defaultColumnName, existing: context.allColumns)
            return .numberStatistic(columns: cols, statistic: stat, output: .add(name: name))

        // MARK: K4-02 Add Column Standard (chạy thẳng khi chọn 2+ cột số)
        case .addStdAdd, .addStdMultiply:
            guard cols.count >= 2, context.allNumbers(cols) else { return nil }
            let op: NumberArithmetic = self == .addStdAdd ? .add : .multiply
            let name = PQColumnNaming.unique(op.defaultColumnName, existing: context.allColumns)
            if cols.count == 2 {
                return .combineNumbers(columns: cols, product: op == .multiply, name: name)
            }
            return .numberArithmetic(column: cols[0], operation: op, operands: cols.dropFirst().map { .column($0) }, output: .add(name: name))
        case .addStdSubtract, .addStdDivide, .addStdIntDivide, .addStdModulo, .addStdPercentOf:
            guard cols.count == 2, context.allNumbers(cols) else { return nil }
            let op: NumberArithmetic = switch self {
            case .addStdSubtract: .subtract
            case .addStdDivide: .divide
            case .addStdIntDivide: .integerDivide
            case .addStdModulo: .modulo
            default: .percentOf
            }
            let name = PQColumnNaming.unique(op.defaultColumnName, existing: context.allColumns)
            return .numberArithmetic(column: cols[0], operation: op, operands: [.column(cols[1])], output: .add(name: name))
        case .addSciPower:
            guard cols.count == 2, context.allNumbers(cols) else { return nil }
            let name = PQColumnNaming.unique("Power", existing: context.allColumns)
            return .numberUnary(columns: [cols[0]], operation: .power(.column(cols[1])), output: .add(name: name))

        // MARK: K4-03 Unary (Scientific, Trigonometry, Rounding, Information)
        case .sciAbs, .sciSqrt, .sciSquare, .sciCube, .sciExp, .sciLog10, .sciLn, .sciFactorial,
             .trigSin, .trigCos, .trigTan, .trigAsin, .trigAcos, .trigAtan,
             .roundUp, .roundDown, .infoIsEven, .infoIsOdd, .infoSign:
            guard !cols.isEmpty, context.allNumbers(cols), let op = unaryOperation else { return nil }
            return .numberUnary(columns: cols, operation: op, output: .replace)
        case .addSciAbs, .addSciSqrt, .addSciSquare, .addSciCube, .addSciExp, .addSciLog10, .addSciLn, .addSciFactorial,
             .addTrigSin, .addTrigCos, .addTrigTan, .addTrigAsin, .addTrigAcos, .addTrigAtan,
             .addRoundUp, .addRoundDown, .addInfoIsEven, .addInfoIsOdd, .addInfoSign:
            guard cols.count == 1, context.allNumbers(cols), let op = unaryOperation else { return nil }
            let name = PQColumnNaming.unique(op.defaultColumnName, existing: context.allColumns)
            return .numberUnary(columns: cols, operation: op, output: .add(name: name))

        // MARK: K4-04 Date bổ sung
        case .dateParse, .addDateParse:
            guard cols.count == 1, context.isPlainText(cols[0]) else { return nil }
            let newName = self == .addDateParse ? PQColumnNaming.unique("Parse", existing: context.allColumns) : nil
            return .extractDate(column: cols[0], kind: .parse, newColumnName: newName)
        case .dateCombineDateTime, .timeCombineDateTime:
            guard let pair = context.dateAndTimePair(cols) else { return nil }
            let remaining = context.allColumns.filter { $0 != pair.date && $0 != pair.time }
            let outputName = PQColumnNaming.unique("Merged", existing: remaining)
            return .combineDateAndTime(dateColumn: pair.date, timeColumn: pair.time, output: .replace, outputName: outputName)
        case .addDateCombineDateTime, .addTimeCombineDateTime:
            guard let pair = context.dateAndTimePair(cols) else { return nil }
            let outputName = PQColumnNaming.unique("Merged", existing: context.allColumns)
            return .combineDateAndTime(dateColumn: pair.date, timeColumn: pair.time, output: .add(name: outputName))
        case .addDateSubtractDays:
            guard cols.count == 2,
                  context.isDateLike(cols[0]), context.isDateLike(cols[1]),
                  context.resolvedMColumnType(of: cols[0]) == context.resolvedMColumnType(of: cols[1]) else { return nil }
            let outputName = PQColumnNaming.unique(TemporalSubtractKind.date.defaultColumnName, existing: context.allColumns)
            return .subtractTemporal(leftColumn: cols[0], rightColumn: cols[1], kind: .date, outputName: outputName)
        case .dateEarliest, .dateLatest:
            guard cols.count == 1, context.isDateLike(cols[0]) else { return nil }
            return .dateExtremum(column: cols[0], kind: self == .dateEarliest ? .earliest : .latest, output: .replace)
        case .dateAge, .dateOnly, .dateStartOfYear, .dateEndOfYear, .dateDaysInMonth,
             .dateStartOfQuarter, .dateEndOfQuarter, .dateWeekOfYear, .dateWeekOfMonth,
             .dateStartOfWeek, .dateEndOfWeek, .dateDayOfWeek, .dateDayOfYear, .dateStartOfDay, .dateEndOfDay,
             .addDateAge, .addDateOnly, .addDateStartOfYear, .addDateEndOfYear, .addDateDaysInMonth,
             .addDateStartOfQuarter, .addDateEndOfQuarter, .addDateWeekOfYear, .addDateWeekOfMonth,
             .addDateStartOfWeek, .addDateEndOfWeek, .addDateDayOfWeek, .addDateDayOfYear, .addDateStartOfDay, .addDateEndOfDay:
            guard cols.count == 1, context.isDateLike(cols[0]), let kind = dot2DateKind else { return nil }
            let newName = isDot2AddColumn ? PQColumnNaming.unique(kind.defaultColumnName, existing: context.allColumns) : nil
            return .extractDate(column: cols[0], kind: kind, newColumnName: newName, sourceType: context.resolvedMColumnType(of: cols[0]))

        // MARK: K4-05 Time
        case .timeParse, .addTimeParse:
            guard cols.count == 1, context.isPlainText(cols[0]) else { return nil }
            let output: ColumnOutput = self == .addTimeParse
                ? .add(name: PQColumnNaming.unique("Parse", existing: context.allColumns))
                : .replace
            return .extractTime(column: cols[0], kind: .parse, output: output)
        case .timeLocal, .addTimeLocal:
            guard cols.count == 1, context.isDateTimeZone(cols[0]) else { return nil }
            let output: ColumnOutput = self == .addTimeLocal
                ? .add(name: PQColumnNaming.unique("Local Time", existing: context.allColumns))
                : .replace
            return .extractTime(column: cols[0], kind: .localTime, output: output, sourceType: .dateTimeZone)
        case .timeEarliest, .timeLatest:
            guard cols.count == 1, context.isTimeOnly(cols[0]) else { return nil }
            return .timeExtremum(column: cols[0], kind: self == .timeEarliest ? .earliest : .latest, output: .replace)
        case .addTimeSubtract:
            guard cols.count == 2, context.isTimeOnly(cols[0]), context.isTimeOnly(cols[1]) else { return nil }
            let outputName = PQColumnNaming.unique(TemporalSubtractKind.time.defaultColumnName, existing: context.allColumns)
            return .subtractTemporal(leftColumn: cols[0], rightColumn: cols[1], kind: .time, outputName: outputName)
        case .timeOnly, .timeHour, .timeStartOfHour, .timeEndOfHour, .timeMinute, .timeSecond,
             .addTimeOnly, .addTimeHour, .addTimeStartOfHour, .addTimeEndOfHour, .addTimeMinute, .addTimeSecond:
            guard cols.count == 1, context.isTimeLike(cols[0]), let kind = dot2TimeKind else { return nil }
            let output: ColumnOutput = isDot2AddColumn
                ? .add(name: PQColumnNaming.unique(kind.defaultColumnName, existing: context.allColumns))
                : .replace
            return .extractTime(column: cols[0], kind: kind, output: output, sourceType: context.resolvedMColumnType(of: cols[0]))

        // MARK: K4-06 Duration
        case .durSum, .durMin, .durMax, .durMedian, .durAverage:
            guard cols.count == 1, context.isDuration(cols[0]) else { return nil }
            let stat: DurationStatistic = switch self {
            case .durSum: .sum
            case .durMin: .minimum
            case .durMax: .maximum
            case .durMedian: .median
            default: .average
            }
            return .durationStatistic(column: cols[0], statistic: stat)
        case .durDays, .durHours, .durMinutes, .durSeconds, .durTotalYears, .durTotalDays, .durTotalHours, .durTotalMinutes, .durTotalSeconds,
             .addDurDays, .addDurHours, .addDurMinutes, .addDurSeconds, .addDurTotalYears, .addDurTotalDays, .addDurTotalHours, .addDurTotalMinutes, .addDurTotalSeconds:
            guard cols.count == 1, context.isDuration(cols[0]), let kind = dot2DurationKind else { return nil }
            let output: ColumnOutput = isDot2AddColumn
                ? .add(name: PQColumnNaming.unique(kind.defaultColumnName, existing: context.allColumns))
                : .replace
            return .extractDuration(column: cols[0], kind: kind, output: output)
        case .addDurSubtract:
            guard cols.count == 2, context.isDuration(cols[0]), context.isDuration(cols[1]) else { return nil }
            let outputName = PQColumnNaming.unique(TemporalSubtractKind.duration.defaultColumnName, existing: context.allColumns)
            return .subtractTemporal(leftColumn: cols[0], rightColumn: cols[1], kind: .duration, outputName: outputName)

        default:
            return nil
        }
    }

    private var statisticKind: NumberStatistic {
        switch self {
        case .statSum, .addStatSum: .sum
        case .statMin, .addStatMin: .minimum
        case .statMax, .addStatMax: .maximum
        case .statMedian, .addStatMedian: .median
        case .statAverage, .addStatAverage: .average
        case .statStdDev, .addStatStdDev: .standardDeviation
        case .statCount, .addStatCount: .count
        default: .countDistinct
        }
    }

    private var unaryOperation: NumberUnaryOperation? {
        switch self {
        case .sciAbs, .addSciAbs: .absolute
        case .sciSqrt, .addSciSqrt: .squareRoot
        case .sciSquare, .addSciSquare: .square
        case .sciCube, .addSciCube: .cube
        case .sciExp, .addSciExp: .exponent
        case .sciLog10, .addSciLog10: .logarithmBase10
        case .sciLn, .addSciLn: .naturalLogarithm
        case .sciFactorial, .addSciFactorial: .factorial
        case .trigSin, .addTrigSin: .sine
        case .trigCos, .addTrigCos: .cosine
        case .trigTan, .addTrigTan: .tangent
        case .trigAsin, .addTrigAsin: .arcSine
        case .trigAcos, .addTrigAcos: .arcCosine
        case .trigAtan, .addTrigAtan: .arcTangent
        case .roundUp, .addRoundUp: .roundUp
        case .roundDown, .addRoundDown: .roundDown
        case .infoIsEven, .addInfoIsEven: .isEven
        case .infoIsOdd, .addInfoIsOdd: .isOdd
        case .infoSign, .addInfoSign: .sign
        default: nil
        }
    }

    private var dot2DateKind: DateExtractKind? {
        switch self {
        case .dateAge, .addDateAge: .age
        case .dateOnly, .addDateOnly: .dateOnly
        case .dateStartOfYear, .addDateStartOfYear: .startOfYear
        case .dateEndOfYear, .addDateEndOfYear: .endOfYear
        case .dateDaysInMonth, .addDateDaysInMonth: .daysInMonth
        case .dateStartOfQuarter, .addDateStartOfQuarter: .startOfQuarter
        case .dateEndOfQuarter, .addDateEndOfQuarter: .endOfQuarter
        case .dateWeekOfYear, .addDateWeekOfYear: .weekOfYear
        case .dateWeekOfMonth, .addDateWeekOfMonth: .weekOfMonth
        case .dateStartOfWeek, .addDateStartOfWeek: .startOfWeek
        case .dateEndOfWeek, .addDateEndOfWeek: .endOfWeek
        case .dateDayOfWeek, .addDateDayOfWeek: .dayOfWeek
        case .dateDayOfYear, .addDateDayOfYear: .dayOfYear
        case .dateStartOfDay, .addDateStartOfDay: .startOfDay
        case .dateEndOfDay, .addDateEndOfDay: .endOfDay
        default: nil
        }
    }

    private var dot2TimeKind: TimeExtractKind? {
        switch self {
        case .timeOnly, .addTimeOnly: .timeOnly
        case .timeHour, .addTimeHour: .hour
        case .timeStartOfHour, .addTimeStartOfHour: .startOfHour
        case .timeEndOfHour, .addTimeEndOfHour: .endOfHour
        case .timeMinute, .addTimeMinute: .minute
        case .timeSecond, .addTimeSecond: .second
        default: nil
        }
    }

    private var dot2DurationKind: DurationExtractKind? {
        switch self {
        case .durDays, .addDurDays: .days
        case .durHours, .addDurHours: .hours
        case .durMinutes, .addDurMinutes: .minutes
        case .durSeconds, .addDurSeconds: .seconds
        case .durTotalYears, .addDurTotalYears: .totalYears
        case .durTotalDays, .addDurTotalDays: .totalDays
        case .durTotalHours, .addDurTotalHours: .totalHours
        case .durTotalMinutes, .addDurTotalMinutes: .totalMinutes
        case .durTotalSeconds, .addDurTotalSeconds: .totalSeconds
        default: nil
        }
    }
}
