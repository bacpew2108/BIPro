import Foundation
import ColumnStore
import MEngine

public enum QueryRibbonTab: String, CaseIterable, Sendable {
    case home
    case transform
    case addColumn
    case view
    case tools

    public var title: String {
        localizedTitle(language: .vi)
    }

    public func localizedTitle(language: ResolvedLanguage) -> String {
        let en = language == .en
        switch self {
        case .home: return en ? "Home" : "Trang chủ"
        case .transform: return en ? "Transform" : "Chuyển đổi"
        case .addColumn: return en ? "Add Column" : "Thêm cột"
        case .view: return en ? "View" : "Xem"
        case .tools: return en ? "Tools" : "Công cụ"
        }
    }
}

public struct QueryRibbonContext: Sendable {
    public var selectedColumns: [String]
    public var columnTypes: [String: DAXType]
    public var allColumns: [String]
    public var rowCount: Int?
    public var replaceOld: String?
    public var replaceNew: String?
    public var replaceOldParameter: String? = nil
    public var replaceNewParameter: String? = nil
    public var filterValues: [MLiteral]?
    public var delimiter: String?
    public var endDelimiter: String?
    public var charCount: Int?
    public var splitColumnCount: Int?
    public var replaceErrorText: String?
    public var customColumnName: String?
    public var customColumnFormula: String?
    public var localeColumnType: MColumnType?
    public var culture: String?
    public var pivotValueColumn: String?
    public var pivotAggregation: PivotAggregation?
    public var firstRow: Int?
    public var alternateKeepRows: Int?
    public var splitPositions: [Int]?
    public var dateColumns: Set<String> = []
    public var columnSourceTypes: [String: MSourceType] = [:]

    public init(
        selectedColumns: [String] = [],
        columnTypes: [String: DAXType] = [:],
        allColumns: [String] = [],
        rowCount: Int? = nil,
        replaceOld: String? = nil,
        replaceNew: String? = nil,
        filterValues: [MLiteral]? = nil,
        delimiter: String? = nil,
        endDelimiter: String? = nil,
        charCount: Int? = nil,
        splitColumnCount: Int? = nil,
        replaceErrorText: String? = nil,
        customColumnName: String? = nil,
        customColumnFormula: String? = nil
    ) {
        self.selectedColumns = selectedColumns
        self.columnTypes = columnTypes
        self.allColumns = allColumns
        self.rowCount = rowCount
        self.replaceOld = replaceOld
        self.replaceNew = replaceNew
        self.filterValues = filterValues
        self.delimiter = delimiter
        self.endDelimiter = endDelimiter
        self.charCount = charCount
        self.splitColumnCount = splitColumnCount
        self.replaceErrorText = replaceErrorText
        self.customColumnName = customColumnName
        self.customColumnFormula = customColumnFormula
    }

    /// Kiểu nguồn quyết định cách viết giá trị thay thế (ngày giờ, binary); nil cho cột thường.
    private func literalSource(of column: String) -> MSourceType? {
        if dateColumns.contains(column) { return .date }
        return columnSourceTypes[column].flatMap { [.date, .time, .duration, .dateTimeZone, .binary].contains($0) ? $0 : nil }
    }

    /// Một giá trị chỉ thay chung được cho các cột cùng kiểu DAX và cùng kiểu nguồn đó.
    func sharesValueKind(_ columns: [String]) -> Bool {
        guard let first = columns.first else { return false }
        return columns.allSatisfy {
            (columnTypes[$0] ?? .string) == (columnTypes[first] ?? .string) && literalSource(of: $0) == literalSource(of: first)
        }
    }

    /// Mọi cột là số thường (nguyên, thập phân, tiền tệ).
    func allNumbers(_ columns: [String]) -> Bool {
        !columns.isEmpty && columns.allSatisfy {
            [.integer, .double, .currency].contains(columnTypes[$0] ?? .string) && literalSource(of: $0) == nil
        }
    }

    func isPlainText(_ column: String) -> Bool {
        columnTypes[column] == .string && literalSource(of: column) == nil
    }

    func isDateLike(_ column: String) -> Bool {
        if dateColumns.contains(column) { return true }
        let src = columnSourceTypes[column]
        if src == .date || src == .dateTime || src == .dateTimeZone { return true }
        if src == .time || src == .duration || src == .binary { return false }
        return columnTypes[column] == .dateTime
    }

    func isTimeLike(_ column: String) -> Bool {
        let src = columnSourceTypes[column]
        if src == .time || src == .dateTime || src == .dateTimeZone { return true }
        if src == .date || src == .duration || src == .binary { return false }
        if dateColumns.contains(column) { return false }
        return columnTypes[column] == .dateTime
    }

    func isDateOnly(_ column: String) -> Bool {
        if dateColumns.contains(column) { return true }
        return columnSourceTypes[column] == .date
    }

    func isTimeOnly(_ column: String) -> Bool {
        columnSourceTypes[column] == .time
    }

    func dateAndTimePair(_ columns: [String]) -> (date: String, time: String)? {
        guard columns.count == 2 else { return nil }
        if isDateOnly(columns[0]) && isTimeOnly(columns[1]) { return (columns[0], columns[1]) }
        if isTimeOnly(columns[0]) && isDateOnly(columns[1]) { return (columns[1], columns[0]) }
        return nil
    }

    func isDateTimeZone(_ column: String) -> Bool {
        columnSourceTypes[column] == .dateTimeZone
    }

    func isDuration(_ column: String) -> Bool {
        columnSourceTypes[column] == .duration
    }

    func resolvedMColumnType(of column: String) -> MColumnType {
        if dateColumns.contains(column) { return .date }
        return MColumnTypeCatalog.defaultType(for: columnTypes[column], sourceType: columnSourceTypes[column])
    }

    func replacementLiteral(_ raw: String, for column: String, defaultType: DAXType = .string) -> MLiteral? {
        QueryRibbonCommand.replacementLiteral(raw, type: columnTypes[column] ?? defaultType, sourceType: literalSource(of: column))
    }
}

public enum QueryRibbonCommand: String, CaseIterable, Sendable {
    // Trang chủ (Home)
    case removeColumns
    case chooseColumns
    case sortAscending
    case sortDescending
    case keepTopRows
    case keepBottomRows
    case keepRowRange
    case keepDuplicates
    case keepErrorRows
    case removeTopRows
    case removeBottomRows
    case removeAlternateRows
    case removeBlankRows
    case removeErrorRows
    case removeDuplicates
    case promoteHeaders
    case changeTypeWholeNumber
    case changeTypeDecimal
    case changeTypeFixedDecimal
    case changeTypePercentage
    case changeTypeText
    case changeTypeDate
    case changeTypeDateTime
    case changeTypeTime
    case changeTypeDateTimeZone
    case changeTypeDuration
    case changeTypeLogical
    case changeTypeBinary
    case changeTypeUsingLocale
    case replaceValue
    case filterEquals

    // Chuyển đổi (Transform)
    case reverseRows
    case fillDown
    case fillUp
    case replaceErrors
    case formatLowercase
    case formatUppercase
    case formatCapitalizeEachWord
    case formatTrim
    case formatClean
    case splitByDelimiter
    case splitByNumberOfChars
    case splitByPositions
    case splitLowercaseToUppercase
    case splitUppercaseToLowercase
    case splitDigitToNonDigit
    case splitNonDigitToDigit
    case extractLength
    case extractFirstChars
    case extractLastChars
    case extractBeforeDelimiter
    case extractAfterDelimiter
    case extractBetweenDelimiters
    case dateYear
    case dateQuarter
    case dateMonth
    case dateMonthName
    case dateDay
    case dateDayName
    case dateStartOfMonth
    case dateEndOfMonth
    case groupByCount
    case unpivotColumns
    case unpivotOtherColumns
    case unpivotSelectedColumns
    case pivot
    case moveLeft, moveRight, moveToBeginning, moveToEnd

    // Thêm cột (Add Column)
    case addIndexColumnFrom0
    case addIndexColumnFrom1
    case addCustomColumn
    case duplicateColumn
    case addExtractLength
    case addExtractFirstChars
    case addExtractLastChars
    case addExtractBeforeDelimiter
    case addExtractAfterDelimiter
    case addExtractBetweenDelimiters
    case addDateYear
    case addDateQuarter
    case addDateMonth
    case addDateMonthName
    case addDateDay
    case addDateDayName
    case addDateStartOfMonth
    case addDateEndOfMonth

    // MARK: Phase K Đợt 2 (K3 + K4)
    case transpose
    case countRows
    case convertToList
    case mergeColumns, addMergeColumns
    case parseXML, parseJSON, addParseXML, addParseJSON
    case formatAddPrefix, formatAddSuffix
    case addFormatLowercase, addFormatUppercase, addFormatCapitalizeEachWord, addFormatTrim, addFormatClean, addFormatAddPrefix, addFormatAddSuffix
    case addIndexColumnCustom

    case statSum, statMin, statMax, statMedian, statAverage, statStdDev, statCount, statCountDistinct
    case addStatSum, addStatMin, addStatMax, addStatMedian, addStatAverage, addStatStdDev, addStatCount, addStatCountDistinct

    case stdAdd, stdMultiply, stdSubtract, stdDivide, stdIntDivide, stdModulo, stdPercentage, stdPercentOf
    case addStdAdd, addStdMultiply, addStdSubtract, addStdDivide, addStdIntDivide, addStdModulo, addStdPercentage, addStdPercentOf

    case sciAbs, sciSqrt, sciSquare, sciCube, sciPower, sciExp, sciLog10, sciLn, sciFactorial
    case addSciAbs, addSciSqrt, addSciSquare, addSciCube, addSciPower, addSciExp, addSciLog10, addSciLn, addSciFactorial
    case trigSin, trigCos, trigTan, trigAsin, trigAcos, trigAtan
    case addTrigSin, addTrigCos, addTrigTan, addTrigAsin, addTrigAcos, addTrigAtan
    case roundUp, roundDown, roundDigits
    case addRoundUp, addRoundDown, addRoundDigits
    case infoIsEven, infoIsOdd, infoSign
    case addInfoIsEven, addInfoIsOdd, addInfoSign

    case dateAge, dateOnly, dateParse, dateCombineDateTime, dateStartOfYear, dateEndOfYear, dateDaysInMonth
    case dateStartOfQuarter, dateEndOfQuarter, dateWeekOfYear, dateWeekOfMonth, dateStartOfWeek, dateEndOfWeek
    case dateDayOfWeek, dateDayOfYear, dateStartOfDay, dateEndOfDay, dateEarliest, dateLatest
    case addDateAge, addDateOnly, addDateParse, addDateCombineDateTime, addDateSubtractDays, addDateStartOfYear, addDateEndOfYear, addDateDaysInMonth
    case addDateStartOfQuarter, addDateEndOfQuarter, addDateWeekOfYear, addDateWeekOfMonth, addDateStartOfWeek, addDateEndOfWeek
    case addDateDayOfWeek, addDateDayOfYear, addDateStartOfDay, addDateEndOfDay

    case timeOnly, timeLocal, timeParse, timeCombineDateTime, timeHour, timeStartOfHour, timeEndOfHour, timeMinute, timeSecond, timeEarliest, timeLatest
    case addTimeOnly, addTimeLocal, addTimeParse, addTimeCombineDateTime, addTimeSubtract, addTimeHour, addTimeStartOfHour, addTimeEndOfHour, addTimeMinute, addTimeSecond

    case durDays, durHours, durMinutes, durSeconds, durTotalYears, durTotalDays, durTotalHours, durTotalMinutes, durTotalSeconds
    case durMultiply, durDivide, durSum, durMin, durMax, durMedian, durAverage
    case addDurDays, addDurHours, addDurMinutes, addDurSeconds, addDurTotalYears, addDurTotalDays, addDurTotalHours, addDurTotalMinutes, addDurTotalSeconds
    case addDurMultiply, addDurDivide, addDurSubtract

    public var title: String {
        localizedTitle(language: .vi)
    }

    public func localizedTitle(language: ResolvedLanguage) -> String {
        let en = language == .en
        switch self {
        case .removeColumns: return en ? "Remove Columns" : "Xoá cột"
        case .chooseColumns: return en ? "Choose Columns" : "Chọn cột"
        case .sortAscending: return en ? "Sort Ascending" : "Sắp xếp tăng dần"
        case .sortDescending: return en ? "Sort Descending" : "Sắp xếp giảm dần"
        case .keepTopRows: return en ? "Keep Top Rows" : "Giữ N dòng đầu"
        case .keepBottomRows: return en ? "Keep Bottom Rows" : "Giữ N dòng cuối"
        case .keepRowRange: return en ? "Keep Range of Rows" : "Giữ một khoảng dòng"
        case .keepDuplicates: return en ? "Keep Duplicates" : "Giữ dòng trùng"
        case .keepErrorRows: return en ? "Keep Errors" : "Giữ dòng lỗi"
        case .removeTopRows: return en ? "Remove Top Rows" : "Xoá N dòng đầu"
        case .removeBottomRows: return en ? "Remove Bottom Rows" : "Xoá N dòng cuối"
        case .removeAlternateRows: return en ? "Remove Alternate Rows" : "Xoá dòng xen kẽ"
        case .removeBlankRows: return en ? "Remove Blank Rows" : "Xoá dòng trống"
        case .removeErrorRows: return en ? "Remove Errors" : "Xoá dòng lỗi"
        case .removeDuplicates: return en ? "Remove Duplicates" : "Xoá dòng trùng"
        case .promoteHeaders: return en ? "Use First Row\nas Headers" : "Dùng dòng đầu\nlàm tiêu đề"
        case .changeTypeWholeNumber: return en ? "Whole Number" : "Số nguyên"
        case .changeTypeDecimal: return en ? "Decimal Number" : "Số thập phân"
        case .changeTypeFixedDecimal: return en ? "Fixed decimal number" : "Số thập phân cố định"
        case .changeTypePercentage: return en ? "Percentage" : "Phần trăm"
        case .changeTypeText: return en ? "Text" : "Văn bản"
        case .changeTypeDate: return en ? "Date" : "Ngày"
        case .changeTypeDateTime: return en ? "Date/Time" : "Ngày giờ"
        case .changeTypeTime: return en ? "Time" : "Giờ"
        case .changeTypeDateTimeZone: return en ? "Date/Time/Timezone" : "Ngày/Giờ/Múi giờ"
        case .changeTypeDuration: return en ? "Duration" : "Khoảng thời gian"
        case .changeTypeLogical: return en ? "True/False" : "Đúng-Sai"
        case .changeTypeBinary: return en ? "Binary" : "Nhị phân"
        case .replaceValue: return en ? "Replace Values" : "Thay giá trị"
        case .changeTypeUsingLocale: return en ? "Using Locale" : "Dùng thiết đặt vùng"
        case .moveLeft: return en ? "Left" : "Sang trái"
        case .moveRight: return en ? "Right" : "Sang phải"
        case .moveToBeginning: return en ? "To Beginning" : "Về đầu"
        case .moveToEnd: return en ? "To End" : "Về cuối"
        case .duplicateColumn: return en ? "Duplicate Column" : "Nhân đôi cột"
        case .filterEquals: return en ? "Filter Rows" : "Lọc theo giá trị"
        case .reverseRows: return en ? "Reverse Rows" : "Đảo thứ tự dòng"
        case .fillDown: return en ? "Fill Down" : "Điền xuống"
        case .fillUp: return en ? "Fill Up" : "Điền lên"
        case .replaceErrors: return en ? "Replace Errors" : "Thay lỗi"
        case .formatLowercase: return en ? "lowercase" : "chữ thường"
        case .formatUppercase: return en ? "UPPERCASE" : "CHỮ HOA"
        case .formatCapitalizeEachWord: return en ? "Capitalize Each Word" : "Viết Hoa Mỗi Từ"
        case .formatTrim: return en ? "Trim" : "Cắt khoảng trắng"
        case .formatClean: return en ? "Clean" : "Làm sạch"
        case .splitByDelimiter: return en ? "By Delimiter" : "Theo dấu phân cách"
        case .splitByNumberOfChars: return en ? "By Number of Characters" : "Theo số ký tự"
        case .splitByPositions: return en ? "By Positions" : "Theo vị trí"
        case .splitLowercaseToUppercase: return en ? "By Lowercase to Uppercase" : "Từ chữ thường sang chữ hoa"
        case .splitUppercaseToLowercase: return en ? "By Uppercase to Lowercase" : "Từ chữ hoa sang chữ thường"
        case .splitDigitToNonDigit: return en ? "By Digit to Non-Digit" : "Từ chữ số sang ký tự khác"
        case .splitNonDigitToDigit: return en ? "By Non-Digit to Digit" : "Từ ký tự khác sang chữ số"
        case .extractLength, .addExtractLength: return en ? "Length" : "Độ dài"
        case .extractFirstChars, .addExtractFirstChars: return en ? "First Characters" : "Ký tự đầu"
        case .extractLastChars, .addExtractLastChars: return en ? "Last Characters" : "Ký tự cuối"
        case .extractBeforeDelimiter, .addExtractBeforeDelimiter: return en ? "Text Before Delimiter" : "Trước dấu phân cách"
        case .extractAfterDelimiter, .addExtractAfterDelimiter: return en ? "Text After Delimiter" : "Sau dấu phân cách"
        case .extractBetweenDelimiters, .addExtractBetweenDelimiters: return en ? "Text Between Delimiters" : "Giữa 2 dấu phân cách"
        case .dateYear, .addDateYear: return en ? "Year" : "Năm"
        case .dateQuarter, .addDateQuarter: return en ? "Quarter" : "Quý"
        case .dateMonth, .addDateMonth: return en ? "Month" : "Tháng"
        case .dateMonthName, .addDateMonthName: return en ? "Name of Month" : "Tên tháng"
        case .dateDay, .addDateDay: return en ? "Day" : "Ngày"
        case .dateDayName, .addDateDayName: return en ? "Name of Day" : "Tên thứ"
        case .dateStartOfMonth, .addDateStartOfMonth: return en ? "Start of Month" : "Đầu tháng"
        case .dateEndOfMonth, .addDateEndOfMonth: return en ? "End of Month" : "Cuối tháng"
        case .groupByCount: return en ? "Group By" : "Nhóm theo"
        case .unpivotColumns: return en ? "Unpivot Columns" : "Bỏ xoay cột"
        case .unpivotOtherColumns: return en ? "Unpivot Other Columns" : "Bỏ xoay các cột khác"
        case .unpivotSelectedColumns: return en ? "Unpivot Only Selected Columns" : "Chỉ bỏ xoay cột đã chọn"
        case .pivot: return en ? "Pivot Column" : "Xoay cột"
        case .addIndexColumnFrom0: return en ? "From 0" : "Từ 0"
        case .addIndexColumnFrom1: return en ? "From 1" : "Từ 1"
        case .addCustomColumn: return en ? "Custom Column" : "Cột tuỳ chỉnh"
        default: return dot2LocalizedTitle(language: language)
        }
    }

    public var tab: QueryRibbonTab {
        switch self {
        case .removeColumns, .chooseColumns, .sortAscending, .sortDescending, .keepTopRows, .keepBottomRows,
             .keepRowRange, .keepDuplicates, .keepErrorRows, .removeTopRows, .removeBottomRows, .removeAlternateRows,
             .removeBlankRows, .removeErrorRows,
             .removeDuplicates, .promoteHeaders, .changeTypeWholeNumber, .changeTypeDecimal,
             .changeTypeFixedDecimal, .changeTypePercentage,
             .changeTypeText, .changeTypeDate, .changeTypeDateTime, .changeTypeTime,
             .changeTypeDateTimeZone, .changeTypeDuration, .changeTypeLogical, .changeTypeBinary,
             .replaceValue, .filterEquals, .changeTypeUsingLocale:
            return .home
        case .reverseRows, .fillDown, .fillUp, .replaceErrors, .formatLowercase, .formatUppercase,
             .formatCapitalizeEachWord, .formatTrim, .formatClean, .splitByDelimiter, .splitByNumberOfChars, .splitByPositions,
             .splitLowercaseToUppercase, .splitUppercaseToLowercase, .splitDigitToNonDigit, .splitNonDigitToDigit,
             .extractLength, .extractFirstChars, .extractLastChars, .extractBeforeDelimiter, .extractAfterDelimiter, .extractBetweenDelimiters,
             .dateYear, .dateQuarter, .dateMonth, .dateMonthName, .dateDay, .dateDayName, .dateStartOfMonth, .dateEndOfMonth,
             .groupByCount, .unpivotColumns, .unpivotOtherColumns, .unpivotSelectedColumns, .pivot,
             .moveLeft, .moveRight, .moveToBeginning, .moveToEnd:
            return .transform
        case .addIndexColumnFrom0, .addIndexColumnFrom1, .addCustomColumn, .duplicateColumn,
             .addExtractLength, .addExtractFirstChars, .addExtractLastChars, .addExtractBeforeDelimiter, .addExtractAfterDelimiter, .addExtractBetweenDelimiters,
             .addDateYear, .addDateQuarter, .addDateMonth, .addDateMonthName, .addDateDay, .addDateDayName, .addDateStartOfMonth, .addDateEndOfMonth:
            return .addColumn
        default:
            return dot2Tab
        }
    }

    public var isAvailable: Bool {
        return true
    }

    public var symbol: String {
        switch self {
        case .removeColumns: return "xmark.bin"
        case .chooseColumns: return "rectangle.grid.1x2"
        case .sortAscending: return "arrow.up"
        case .sortDescending: return "arrow.down"
        case .keepTopRows, .keepBottomRows, .keepRowRange: return "arrow.up.to.line"
        case .removeTopRows, .removeBottomRows, .removeAlternateRows, .removeBlankRows: return "arrow.down.to.line"
        case .removeDuplicates, .keepDuplicates: return "person.2.slash"
        case .removeErrorRows, .keepErrorRows: return "exclamationmark.circle"
        case .promoteHeaders: return "tablecells.fill"
        case .changeTypeWholeNumber: return "number"
        case .changeTypeDecimal: return "number.circle"
        case .changeTypeFixedDecimal: return "dollarsign"
        case .changeTypePercentage: return "percent"
        case .changeTypeText: return "textformat"
        case .changeTypeDate: return "calendar"
        case .changeTypeDateTime: return "calendar.badge.clock"
        case .changeTypeTime: return "clock"
        case .changeTypeDateTimeZone: return "globe.badge.chevron.backward"
        case .changeTypeDuration: return "stopwatch"
        case .changeTypeLogical: return "checkmark.square"
        case .changeTypeBinary: return "01.square"
        case .changeTypeUsingLocale: return "globe"
        case .moveLeft, .moveRight, .moveToBeginning, .moveToEnd: return "arrow.left.arrow.right"
        case .duplicateColumn: return "plus.square.on.square"
        case .replaceValue: return "arrow.triangle.2.circlepath"
        case .filterEquals: return "line.3.horizontal.decrease.circle"
        case .reverseRows: return "arrow.up.arrow.down"
        case .fillDown: return "arrow.down.to.line.compact"
        case .fillUp: return "arrow.up.to.line.compact"
        case .replaceErrors: return "exclamationmark.arrow.triangle.2.circlepath"
        case .formatLowercase, .formatUppercase, .formatCapitalizeEachWord, .formatTrim, .formatClean:
            return "textformat"
        case .splitByDelimiter, .splitByNumberOfChars, .splitByPositions,
             .splitLowercaseToUppercase, .splitUppercaseToLowercase, .splitDigitToNonDigit, .splitNonDigitToDigit:
            return "rectangle.split.2x1"
        case .extractLength, .extractFirstChars, .extractLastChars, .extractBeforeDelimiter, .extractAfterDelimiter, .extractBetweenDelimiters,
             .addExtractLength, .addExtractFirstChars, .addExtractLastChars, .addExtractBeforeDelimiter, .addExtractAfterDelimiter, .addExtractBetweenDelimiters:
            return "scissors"
        case .dateYear, .dateQuarter, .dateMonth, .dateMonthName, .dateDay, .dateDayName, .dateStartOfMonth, .dateEndOfMonth,
             .addDateYear, .addDateQuarter, .addDateMonth, .addDateMonthName, .addDateDay, .addDateDayName, .addDateStartOfMonth, .addDateEndOfMonth:
            return "calendar"
        case .groupByCount: return "rectangle.3.group"
        case .unpivotColumns, .unpivotOtherColumns, .unpivotSelectedColumns: return "tablecells.badge.ellipsis"
        case .pivot: return "tablecells"
        case .addIndexColumnFrom0, .addIndexColumnFrom1: return "list.number"
        case .addCustomColumn: return "plus.rectangle"
        default: return dot2Symbol
        }
    }

    public var needsParameters: Bool {
        switch self {
        case .keepTopRows, .keepBottomRows, .keepRowRange, .removeTopRows, .removeBottomRows, .removeAlternateRows,
             .replaceValue, .replaceErrors, .filterEquals, .chooseColumns, .changeTypeUsingLocale,
             .splitByDelimiter, .splitByNumberOfChars, .splitByPositions,
             .extractFirstChars, .extractLastChars, .extractBeforeDelimiter, .extractAfterDelimiter, .extractBetweenDelimiters,
             .addExtractFirstChars, .addExtractLastChars, .addExtractBeforeDelimiter, .addExtractAfterDelimiter, .addExtractBetweenDelimiters,
             .addCustomColumn, .groupByCount, .pivot,
             .mergeColumns, .addMergeColumns, .formatAddPrefix, .formatAddSuffix, .addFormatAddPrefix, .addFormatAddSuffix,
             .addIndexColumnCustom,
             .stdAdd, .stdMultiply, .stdSubtract, .stdDivide, .stdIntDivide, .stdModulo, .stdPercentage, .stdPercentOf,
             .sciPower, .roundDigits, .addRoundDigits, .durMultiply, .durDivide, .addDurMultiply, .addDurDivide:
            return true
        default:
            return false
        }
    }

    public func stepCommand(context: QueryRibbonContext) -> StepCommand? {
        switch self {
        case .removeColumns:
            guard !context.selectedColumns.isEmpty else { return nil }
            return .removeColumns(context.selectedColumns)

        case .chooseColumns:
            let selected = Set(context.selectedColumns)
            let kept = context.allColumns.filter { selected.contains($0) }
            guard !kept.isEmpty, kept != context.allColumns else { return nil }
            return .selectColumns(kept)

        case .moveLeft, .moveRight, .moveToBeginning, .moveToEnd:
            return reorderedColumns(context: context)

        case .duplicateColumn:
            guard context.selectedColumns.count == 1, let name = context.selectedColumns.first else { return nil }
            let copy = StepFactory.uniqueName("\(name) - Copy", existing: Set(context.allColumns))
            return .duplicateColumn(column: name, newName: copy)

        case .sortAscending:
            guard !context.selectedColumns.isEmpty else { return nil }
            return .sortRows(context.selectedColumns.map { SortKey(column: $0, descending: false) })

        case .sortDescending:
            guard !context.selectedColumns.isEmpty else { return nil }
            return .sortRows(context.selectedColumns.map { SortKey(column: $0, descending: true) })

        case .keepTopRows:
            guard let n = context.rowCount, n >= 1 else { return nil }
            return .keepTopRows(n)
        case .keepBottomRows:
            guard let n = context.rowCount, n >= 1 else { return nil }
            return .keepBottomRows(n)
        case .keepRowRange:
            guard let first = context.firstRow, first >= 1, let count = context.rowCount, count >= 1 else { return nil }
            return .keepRowRange(offset: first - 1, count: count)

        case .removeTopRows:
            guard let n = context.rowCount, n >= 1 else { return nil }
            return .removeTopRows(n)
        case .removeBottomRows:
            guard let n = context.rowCount, n >= 1 else { return nil }
            return .removeBottomRows(n)
        case .removeAlternateRows:
            guard let first = context.firstRow, first >= 1, let remove = context.rowCount, remove >= 1,
                  let keep = context.alternateKeepRows, keep >= 1 else { return nil }
            return .removeAlternateRows(offset: first - 1, remove: remove, keep: keep)
        case .removeBlankRows:
            return context.allColumns.isEmpty ? nil : .removeBlankRows

        case .keepErrorRows, .removeErrorRows:
            guard !context.allColumns.isEmpty else { return nil }
            let selected = Set(context.selectedColumns)
            let columns = context.allColumns.filter { selected.contains($0) }
            return self == .keepErrorRows ? .keepErrorRows(columns) : .removeErrorRows(columns)

        case .keepDuplicates:
            let selected = Set(context.selectedColumns)
            let columns = context.allColumns.filter { selected.contains($0) }
            return columns.isEmpty ? nil : .keepDuplicates(columns)

        case .removeDuplicates:
            guard !context.selectedColumns.isEmpty else { return nil }
            return .removeDuplicates(context.selectedColumns)

        case .promoteHeaders:
            return .promoteHeaders

        case .changeTypeWholeNumber:
            guard !context.selectedColumns.isEmpty else { return nil }
            return .changeType(context.selectedColumns.map { ColumnTypeChange(column: $0, type: .wholeNumber) })

        case .changeTypeDecimal:
            guard !context.selectedColumns.isEmpty else { return nil }
            return .changeType(context.selectedColumns.map { ColumnTypeChange(column: $0, type: .decimal) })

        case .changeTypeFixedDecimal:
            guard !context.selectedColumns.isEmpty else { return nil }
            return .changeType(context.selectedColumns.map { ColumnTypeChange(column: $0, type: .fixedDecimal) })

        case .changeTypePercentage:
            guard !context.selectedColumns.isEmpty else { return nil }
            return .changeType(context.selectedColumns.map { ColumnTypeChange(column: $0, type: .percentage) })

        case .changeTypeText:
            guard !context.selectedColumns.isEmpty else { return nil }
            return .changeType(context.selectedColumns.map { ColumnTypeChange(column: $0, type: .text) })

        case .changeTypeDate:
            guard !context.selectedColumns.isEmpty else { return nil }
            return .changeType(context.selectedColumns.map { ColumnTypeChange(column: $0, type: .date) })

        case .changeTypeDateTime:
            guard !context.selectedColumns.isEmpty else { return nil }
            return .changeType(context.selectedColumns.map { ColumnTypeChange(column: $0, type: .dateTime) })

        case .changeTypeTime:
            guard !context.selectedColumns.isEmpty else { return nil }
            return .changeType(context.selectedColumns.map { ColumnTypeChange(column: $0, type: .time) })

        case .changeTypeDateTimeZone:
            guard !context.selectedColumns.isEmpty else { return nil }
            return .changeType(context.selectedColumns.map { ColumnTypeChange(column: $0, type: .dateTimeZone) })

        case .changeTypeDuration:
            guard !context.selectedColumns.isEmpty else { return nil }
            return .changeType(context.selectedColumns.map { ColumnTypeChange(column: $0, type: .duration) })

        case .changeTypeLogical:
            guard !context.selectedColumns.isEmpty else { return nil }
            return .changeType(context.selectedColumns.map { ColumnTypeChange(column: $0, type: .logical) })

        case .changeTypeBinary:
            guard !context.selectedColumns.isEmpty else { return nil }
            return .changeType(context.selectedColumns.map { ColumnTypeChange(column: $0, type: .binary) })

        case .changeTypeUsingLocale:
            guard !context.selectedColumns.isEmpty, let target = context.localeColumnType,
                  let culture = context.culture, !culture.isEmpty else { return nil }
            return .changeType(context.selectedColumns.map { ColumnTypeChange(column: $0, type: target) }, culture: culture)

        case .replaceValue:
            guard let first = context.selectedColumns.first else { return nil }
            let oldParam = context.replaceOldParameter?.trimmingCharacters(in: .whitespacesAndNewlines)
            let newParam = context.replaceNewParameter?.trimmingCharacters(in: .whitespacesAndNewlines)
            if (oldParam == nil || oldParam?.isEmpty == true) && context.replaceOld == nil { return nil }
            if (newParam == nil || newParam?.isEmpty == true) && context.replaceNew == nil { return nil }
            // V-8: cột khác kiểu, hay cột Binary từ Ribbon, dùng hộp kiểu Any của Desktop: chữ, thay cả giá trị.
            // [SUY ĐOÁN] Số và ngày gõ vào hộp Any cũng thành chữ.
            let numbers = context.allNumbers(context.selectedColumns)
            let anyBox = !numbers && (!context.sharesValueKind(context.selectedColumns) || context.columnSourceTypes[first] == .binary)
            let mixedNumbers = numbers && !context.sharesValueKind(context.selectedColumns)
            func parseValue(_ raw: String) -> MLiteral? {
                if anyBox {
                    return raw.trimmingCharacters(in: .whitespacesAndNewlines) == "(null)" ? .null : .text(raw)
                }
                return mixedNumbers ? Self.replacementLiteral(raw, type: .double) : context.replacementLiteral(raw, for: first)
            }
            let oldLiteral: MLiteral? = if let oldParam, !oldParam.isEmpty { .parameter(oldParam) } else { context.replaceOld.flatMap(parseValue) }
            let newLiteral: MLiteral? = if let newParam, !newParam.isEmpty { .parameter(newParam) } else { context.replaceNew.flatMap(parseValue) }
            guard let oldLiteral, let newLiteral else { return nil }
            return .replaceValue(old: oldLiteral, new: newLiteral, columns: context.selectedColumns, wholeValue: anyBox)

        case .filterEquals:
            guard context.selectedColumns.count == 1,
                  let col = context.selectedColumns.first,
                  let values = context.filterValues,
                  !values.isEmpty else { return nil }
            return .filterEquals(column: col, values: values)

        case .reverseRows:
            return .reverseRows

        case .fillDown:
            guard !context.selectedColumns.isEmpty else { return nil }
            return .fillDown(context.selectedColumns)

        case .fillUp:
            guard !context.selectedColumns.isEmpty else { return nil }
            return .fillUp(context.selectedColumns)

        case .replaceErrors:
            guard !context.selectedColumns.isEmpty, let raw = context.replaceErrorText else { return nil }
            let replacements = context.selectedColumns.compactMap { column -> ErrorReplacement? in
                guard let literal = context.replacementLiteral(raw, for: column, defaultType: .double) else { return nil }
                return ErrorReplacement(column: column, value: literal)
            }
            guard replacements.count == context.selectedColumns.count else { return nil }
            return .replaceErrors(replacements)

        case .formatLowercase:
            guard !context.selectedColumns.isEmpty,
                  context.selectedColumns.allSatisfy({ context.columnTypes[$0] == .string }) else { return nil }
            return .format(.lowercase, columns: context.selectedColumns)

        case .formatUppercase:
            guard !context.selectedColumns.isEmpty,
                  context.selectedColumns.allSatisfy({ context.columnTypes[$0] == .string }) else { return nil }
            return .format(.uppercase, columns: context.selectedColumns)

        case .formatCapitalizeEachWord:
            guard !context.selectedColumns.isEmpty,
                  context.selectedColumns.allSatisfy({ context.columnTypes[$0] == .string }) else { return nil }
            return .format(.capitalizeEachWord, columns: context.selectedColumns)

        case .formatTrim:
            guard !context.selectedColumns.isEmpty,
                  context.selectedColumns.allSatisfy({ context.columnTypes[$0] == .string }) else { return nil }
            return .format(.trim, columns: context.selectedColumns)

        case .formatClean:
            guard !context.selectedColumns.isEmpty,
                  context.selectedColumns.allSatisfy({ context.columnTypes[$0] == .string }) else { return nil }
            return .format(.clean, columns: context.selectedColumns)

        case .splitByDelimiter:
            guard context.selectedColumns.count == 1,
                  let col = context.selectedColumns.first,
                  context.columnTypes[col] == .string,
                  let d = context.delimiter, !d.isEmpty,
                  let n = context.splitColumnCount, n >= 2 else { return nil }
            let into = StepFactory.splitColumnNames(for: col, count: n, existing: context.allColumns)
            return .splitByDelimiter(column: col, delimiter: d, into: into)

        case .splitByNumberOfChars:
            guard context.selectedColumns.count == 1,
                  let col = context.selectedColumns.first,
                  context.columnTypes[col] == .string,
                  let len = context.charCount, len >= 1,
                  let n = context.splitColumnCount, n >= 2 else { return nil }
            let into = StepFactory.splitColumnNames(for: col, count: n, existing: context.allColumns)
            return .splitByRepeatedLengths(column: col, length: len, into: into)

        case .splitByPositions:
            guard context.selectedColumns.count == 1, let column = context.selectedColumns.first,
                  context.columnTypes[column] == .string, let positions = context.splitPositions,
                  positions.count >= 2, positions[0] >= 0,
                  zip(positions, positions.dropFirst()).allSatisfy({ $0.0 < $0.1 }) else { return nil }
            let names = StepFactory.splitColumnNames(for: column, count: positions.count, existing: context.allColumns)
            return .splitByPositions(column: column, positions: positions, into: names)

        case .splitLowercaseToUppercase, .splitUppercaseToLowercase, .splitDigitToNonDigit, .splitNonDigitToDigit:
            guard context.selectedColumns.count == 1, let column = context.selectedColumns.first,
                  context.columnTypes[column] == .string else { return nil }
            let transition: TextSplitTransition = switch self {
            case .splitLowercaseToUppercase: .lowercaseToUppercase
            case .splitUppercaseToLowercase: .uppercaseToLowercase
            case .splitDigitToNonDigit: .digitToNonDigit
            default: .nonDigitToDigit
            }
            return .splitByTransition(column: column, transition: transition)

        case .extractLength, .addExtractLength:
            guard context.selectedColumns.count == 1, let col = context.selectedColumns.first, context.columnTypes[col] == .string else { return nil }
            let newName = self == .addExtractLength ? StepFactory.uniqueName("Length", existing: Set(context.allColumns)) : nil
            return .extractText(column: col, kind: .length, newColumnName: newName)

        case .extractFirstChars, .addExtractFirstChars:
            guard context.selectedColumns.count == 1, let col = context.selectedColumns.first, context.columnTypes[col] == .string,
                  let n = context.charCount, n >= 0 else { return nil }
            let newName = self == .addExtractFirstChars ? StepFactory.uniqueName("First Characters", existing: Set(context.allColumns)) : nil
            return .extractText(column: col, kind: .firstCharacters(n), newColumnName: newName)

        case .extractLastChars, .addExtractLastChars:
            guard context.selectedColumns.count == 1, let col = context.selectedColumns.first, context.columnTypes[col] == .string,
                  let n = context.charCount, n >= 0 else { return nil }
            let newName = self == .addExtractLastChars ? StepFactory.uniqueName("Last Characters", existing: Set(context.allColumns)) : nil
            return .extractText(column: col, kind: .lastCharacters(n), newColumnName: newName)

        case .extractBeforeDelimiter, .addExtractBeforeDelimiter:
            guard context.selectedColumns.count == 1, let col = context.selectedColumns.first, context.columnTypes[col] == .string,
                  let d = context.delimiter, !d.isEmpty else { return nil }
            let newName = self == .addExtractBeforeDelimiter ? StepFactory.uniqueName("Text Before Delimiter", existing: Set(context.allColumns)) : nil
            return .extractText(column: col, kind: .beforeDelimiter(d), newColumnName: newName)

        case .extractAfterDelimiter, .addExtractAfterDelimiter:
            guard context.selectedColumns.count == 1, let col = context.selectedColumns.first, context.columnTypes[col] == .string,
                  let d = context.delimiter, !d.isEmpty else { return nil }
            let newName = self == .addExtractAfterDelimiter ? StepFactory.uniqueName("Text After Delimiter", existing: Set(context.allColumns)) : nil
            return .extractText(column: col, kind: .afterDelimiter(d), newColumnName: newName)

        case .extractBetweenDelimiters, .addExtractBetweenDelimiters:
            guard context.selectedColumns.count == 1, let col = context.selectedColumns.first, context.columnTypes[col] == .string,
                  let s = context.delimiter, !s.isEmpty, let e = context.endDelimiter, !e.isEmpty else { return nil }
            let newName = self == .addExtractBetweenDelimiters ? StepFactory.uniqueName("Text Between Delimiters", existing: Set(context.allColumns)) : nil
            return .extractText(column: col, kind: .betweenDelimiters(start: s, end: e), newColumnName: newName)

        case .dateYear, .dateQuarter, .dateMonth, .dateMonthName, .dateDay, .dateDayName, .dateStartOfMonth, .dateEndOfMonth,
             .addDateYear, .addDateQuarter, .addDateMonth, .addDateMonthName, .addDateDay, .addDateDayName, .addDateStartOfMonth, .addDateEndOfMonth:
            guard context.selectedColumns.count == 1, let col = context.selectedColumns.first,
                  context.isDateLike(col) else { return nil }
            let (kind, isAdd): (DateExtractKind, Bool) = switch self {
            case .dateYear: (.year, false)
            case .dateQuarter: (.quarter, false)
            case .dateMonth: (.month, false)
            case .dateMonthName: (.monthName, false)
            case .dateDay: (.day, false)
            case .dateDayName: (.dayOfWeekName, false)
            case .dateStartOfMonth: (.startOfMonth, false)
            case .dateEndOfMonth: (.endOfMonth, false)
            case .addDateYear: (.year, true)
            case .addDateQuarter: (.quarter, true)
            case .addDateMonth: (.month, true)
            case .addDateMonthName: (.monthName, true)
            case .addDateDay: (.day, true)
            case .addDateDayName: (.dayOfWeekName, true)
            case .addDateStartOfMonth: (.startOfMonth, true)
            case .addDateEndOfMonth: (.endOfMonth, true)
            default: (.year, false)
            }
            let newName = isAdd ? PQColumnNaming.unique(kind.defaultColumnName, existing: context.allColumns) : nil
            return .extractDate(column: col, kind: kind, newColumnName: newName, sourceType: context.resolvedMColumnType(of: col))

        case .groupByCount:
            guard !context.selectedColumns.isEmpty else { return nil }
            return .groupByCount(keys: context.selectedColumns, newColumn: "Count")

        case .unpivotColumns, .unpivotOtherColumns, .unpivotSelectedColumns:
            return unpivotCommand(context: context)

        case .pivot:
            guard context.selectedColumns.count == 1, let attribute = context.selectedColumns.first,
                  context.allColumns.contains(attribute),
                  let value = context.pivotValueColumn, value != attribute, context.allColumns.contains(value),
                  let aggregation = context.pivotAggregation,
                  aggregation.isAvailable(for: context.columnTypes[value]) else { return nil }
            let needsText = context.columnTypes[attribute].map { $0 != .string } ?? false
            return .pivot(attributeColumn: attribute, valueColumn: value, aggregation: aggregation,
                          convertAttributeToText: needsText)

        case .addIndexColumnFrom0:
            return .addIndexColumn(start: 0, step: 1)

        case .addIndexColumnFrom1:
            return .addIndexColumn(start: 1, step: 1)

        case .addCustomColumn:
            guard let name = context.customColumnName?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !name.isEmpty,
                  let formula = context.customColumnFormula?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !formula.isEmpty else { return nil }
            return .addCustomColumn(name: name, formula: formula)

        default:
            return dot2StepCommand(context: context)
        }
    }

    private func unpivotCommand(context: QueryRibbonContext) -> StepCommand? {
        let selection = Set(context.selectedColumns)
        let selected = context.allColumns.filter { selection.contains($0) }
        guard !selected.isEmpty else { return nil }
        let unselected = context.allColumns.filter { !selection.contains($0) }
        let kept = self == .unpivotOtherColumns ? selected : unselected
        let attribute = StepFactory.uniqueName("Attribute", existing: Set(kept))
        let value = StepFactory.uniqueName("Value", existing: Set(kept))
        switch self {
        case .unpivotColumns:
            return .unpivotColumns(keep: kept, attribute: attribute, value: value)
        case .unpivotOtherColumns:
            guard !unselected.isEmpty else { return nil }
            return .unpivotOtherColumns(keep: kept, attribute: attribute, value: value)
        case .unpivotSelectedColumns:
            return .unpivotSelectedColumns(selected, attribute: attribute, value: value)
        default: return nil
        }
    }

    private func reorderedColumns(context: QueryRibbonContext) -> StepCommand? {
        let selected = Set(context.selectedColumns)
        var columns = context.allColumns
        switch self {
        case .moveLeft:
            for index in columns.indices.dropFirst() where selected.contains(columns[index]) && !selected.contains(columns[index - 1]) {
                columns.swapAt(index, index - 1)
            }
        case .moveRight:
            for index in columns.indices.dropLast().reversed() where selected.contains(columns[index]) && !selected.contains(columns[index + 1]) {
                columns.swapAt(index, index + 1)
            }
        case .moveToBeginning, .moveToEnd:
            let moved = columns.filter { selected.contains($0) }
            let remaining = columns.filter { !selected.contains($0) }
            columns = self == .moveToBeginning ? moved + remaining : remaining + moved
        default: return nil
        }
        return columns == context.allColumns ? nil : .reorderColumns(columns)
    }

    static func replacementLiteral(_ raw: String, type: DAXType, sourceType: MSourceType? = nil) -> MLiteral? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed == "(null)" { return .null }
        // DateTimeZone và Binary lưu dạng chữ nên phải xét kiểu nguồn trước kiểu DAX.
        let special = sourceType.flatMap { [.time, .duration, .dateTimeZone, .binary].contains($0) ? $0 : nil }
        if type == .string, special == nil { return .text(raw) }
        if trimmed.isEmpty || trimmed.lowercased() == "null" { return .null }
        // [SUY ĐOÁN] Replace Errors trên Binary chỉ nhận null (`temporalLiteral` trả nil). Chưa xem Desktop.
        if let special { return FilterRowsDialogModel.temporalLiteral(trimmed, sourceType: special) }
        let dateOnly = sourceType == .date
        switch type {
        case .integer: return Int64(trimmed).map { .number(Double($0)) }
        case .double, .currency:
            guard let number = Double(trimmed), number.isFinite else { return nil }
            return .number(number)
        case .boolean:
            switch trimmed.lowercased() {
            case "true": return .logical(true)
            case "false": return .logical(false)
            default: return nil
            }
        case .dateTime:
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.timeZone = TimeZone(secondsFromGMT: 0)
            let formats = dateOnly ? ["yyyy-MM-dd"] : ["yyyy-MM-dd", "yyyy-MM-dd HH:mm:ss", "yyyy-MM-dd'T'HH:mm:ss"]
            for format in formats {
                formatter.dateFormat = format
                if let date = formatter.date(from: trimmed), formatter.string(from: date) == trimmed {
                    return MLiteral(.dateTime(date.timeIntervalSince1970 / 86_400 + 25_569), dateOnly: dateOnly)
                }
            }
            return nil
        case .string: return .text(raw)
        }
    }

    public func isEnabled(context: QueryRibbonContext) -> Bool {
        guard isAvailable else { return false }
        if needsParameters {
            switch self {
            case .keepTopRows, .keepBottomRows, .keepRowRange, .removeTopRows, .removeBottomRows, .removeAlternateRows,
                 .addCustomColumn, .groupByCount:
                return true
            case .chooseColumns:
                return !context.allColumns.isEmpty
            case .changeTypeUsingLocale:
                return !context.selectedColumns.isEmpty
            case .replaceValue, .replaceErrors:
                return !context.selectedColumns.isEmpty
            case .filterEquals:
                return context.selectedColumns.count == 1
            case .pivot:
                guard context.selectedColumns.count == 1, let attribute = context.selectedColumns.first else { return false }
                return context.allColumns.contains(attribute) && context.allColumns.count > 1
            case .splitByDelimiter, .splitByNumberOfChars, .splitByPositions,
                 .extractFirstChars, .extractLastChars, .extractBeforeDelimiter, .extractAfterDelimiter, .extractBetweenDelimiters,
                 .addExtractFirstChars, .addExtractLastChars, .addExtractBeforeDelimiter, .addExtractAfterDelimiter, .addExtractBetweenDelimiters:
                guard context.selectedColumns.count == 1, let col = context.selectedColumns.first else { return false }
                return context.columnTypes[col] == .string
            default:
                return dot2IsEnabled(context: context)
            }
        } else {
            if let special = dot2DirectIsEnabled(context: context) { return special }
            return stepCommand(context: context) != nil
        }
    }
}

extension PivotAggregation {
    func isAvailable(for type: DAXType?) -> Bool {
        switch self {
        case .sum, .average, .median:
            return type == .integer || type == .double || type == .currency
        default:
            return true
        }
    }

    @MainActor var localizedTitle: String {
        switch self {
        case .noAggregation: bi("Không tổng hợp", "Don't aggregate")
        case .countAll: bi("Đếm tất cả", "Count (all)")
        case .countNonNull: bi("Đếm giá trị không rỗng", "Count (not blank)")
        case .minimum: bi("Nhỏ nhất", "Minimum")
        case .maximum: bi("Lớn nhất", "Maximum")
        case .median: bi("Trung vị", "Median")
        case .sum: bi("Tổng", "Sum")
        case .average: bi("Trung bình", "Average")
        }
    }
}
