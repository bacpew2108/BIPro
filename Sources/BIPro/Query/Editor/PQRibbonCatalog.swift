// Phase J (US2, T019): Ribbon Power Query khai báo theo dữ liệu, đúng 6 tab, nhóm và thứ tự của Power BI Desktop 2.159
// (`specs/018-j-chinh-giao-dien/spec.md`, "Quan sát Power BI"; quy tắc ở `data-model.md` §3).
//
// Nút BI Pro đã làm gọi lệnh sẵn có; nút chưa làm giữ đúng vị trí, xám và nêu lý do (hiến pháp: không ẩn).
//
// Lệnh BI Pro cũ → vị trí mới (nút Power BI gần nghĩa nhất):
// - keepTopRows, filterEquals → Home ▸ Keep Rows ⌄ · removeTopRows, removeDuplicates → Home ▸ Remove Rows ⌄
// - changeType* → Data Type ⌄ (Home, Transform) · promoteHeaders → Use First Row as Headers (Home, Transform)
// - replaceValue → Home ▸ Replace Values; Transform ▸ Replace Values ⌄ (cùng replaceErrors)
// - fillDown, fillUp → Transform ▸ Fill ⌄ · các lệnh unpivot → Transform ▸ Unpivot Columns ⌄
// - format* → Transform ▸ Format ⌄ · extract* → Transform ▸ Extract ⌄ · date* → Transform ▸ Date ⌄
// - split* → Split Column ⌄ (Home, Transform) · groupByCount → Group By (Home, Transform)
// - addIndexColumn* → Add Column ▸ Index Column ⌄ · addCustomColumn → Custom Column
// - addExtract*, addDate* → Add Column ▸ Extract ⌄, Date ⌄
// - Ô "Khung Queries" cũ ở tab View → nút `<` trên khung Queries (như Power BI).

import ColumnStore

/// Ô chọn ở tab View.
enum PQViewToggle: String, CaseIterable, Sendable {
    case querySettings, formulaBar, monospaced, showWhitespace, columnQuality, columnDistribution, columnProfile, alwaysAllow
}

/// Việc trên Ribbon không phải một bước biến đổi.
enum PQAction: String, CaseIterable, Sendable {
    case closeAndApply, apply, close, merge, mergeAsNew, append, appendAsNew, dependencies, advancedEditor, refreshPreview, goToColumn
    case properties, deleteQuery, duplicateQuery, referenceQuery, newBlankQuery
    case conditionalColumn, invokeCustomFunction, columnFromExamplesAll, columnFromExamplesSelection
    case detectDataType, renameSelectedColumn
    case newSource, newFolderSource, recentSources, enterData, dataSourceSettings
    case manageParameters, newParameter, exportResults, combineFiles
    case diagnoseStep, startDiagnostics, stopDiagnostics, diagnosticOptions
    case runRScript, runPythonScript
}

enum PQTarget: Equatable, Sendable {
    case command(QueryRibbonCommand)
    case action(PQAction)
}

struct PQMenuEntry: Identifiable, Sendable {
    let title: Bilingual
    let target: PQTarget
    var separatorBefore = false
    var id: String { title.en }
}

enum PQItemKind: Sendable {
    /// Bấm là làm.
    case button(PQTarget)
    /// Bấm mở menu.
    case menu([PQMenuEntry])
    /// Nửa trên bấm là làm, mũi tên dưới mở menu (Close & Apply).
    case split(PQTarget, [PQMenuEntry])
    case toggle(PQViewToggle)
    /// Power BI có, BI Pro chưa làm.
    case unsupported(Bilingual)
}

struct PQRibbonItem: Identifiable, Sendable {
    enum Size: Sendable { case large, small, iconOnly, checkbox }

    let id: String
    let title: Bilingual
    let symbol: String
    var size: Size = .small
    /// Vẽ mũi tên `⌄` (Power BI có menu), kể cả khi nút vô hiệu.
    var chevron = false
    let kind: PQItemKind

    private var entries: [PQTarget] {
        switch kind {
        case .button(let target): [target]
        case .menu(let entries): entries.map(\.target)
        case .split(let target, let entries): [target] + entries.map(\.target)
        case .toggle, .unsupported: []
        }
    }

    var commands: [QueryRibbonCommand] { entries.compactMap { if case .command(let c) = $0 { c } else { nil } } }
    var actions: [PQAction] { entries.compactMap { if case .action(let a) = $0 { a } else { nil } } }
    var toggle: PQViewToggle? { if case .toggle(let t) = kind { t } else { nil } }
    var disabledReason: Bilingual? { if case .unsupported(let r) = kind { r } else { nil } }
}

struct PQRibbonGroup: Identifiable, Sendable {
    let id: String
    let title: Bilingual
    let items: [PQRibbonItem]
}

enum PQRibbonCatalog {
    static func groups(for tab: QueryRibbonTab) -> [PQRibbonGroup] {
        switch tab {
        case .home: home
        case .transform: transform
        case .addColumn: addColumn
        case .view: view
        case .tools: tools
        }
    }

    static var allItems: [PQRibbonItem] { QueryRibbonTab.allCases.flatMap { groups(for: $0).flatMap(\.items) } }

    // MARK: - Lý do chưa làm

    private static let noScripts = b("BI Pro không chạy mã R hay Python", "BI Pro doesn't run R or Python scripts")

    // MARK: - Dựng mục

    private static func b(_ vi: String, _ en: String) -> Bilingual { Bilingual(vi: vi, en: en) }

    private static func entry(_ command: QueryRibbonCommand, _ vi: String, _ en: String, separator: Bool = false) -> PQMenuEntry {
        PQMenuEntry(title: b(vi, en), target: .command(command), separatorBefore: separator)
    }

    private static func action(_ action: PQAction, _ vi: String, _ en: String) -> PQMenuEntry {
        PQMenuEntry(title: b(vi, en), target: .action(action))
    }

    private static func item(_ id: String, _ vi: String, _ en: String, _ symbol: String, size: PQRibbonItem.Size = .small,
                             chevron: Bool = false, _ kind: PQItemKind) -> PQRibbonItem {
        PQRibbonItem(id: id, title: b(vi, en), symbol: symbol, size: size, chevron: chevron, kind: kind)
    }

    private static func off(_ id: String, _ vi: String, _ en: String, _ symbol: String, size: PQRibbonItem.Size = .small,
                            chevron: Bool = false, _ reason: Bilingual) -> PQRibbonItem {
        item(id, vi, en, symbol, size: size, chevron: chevron, .unsupported(reason))
    }

    private static func menu(_ id: String, _ vi: String, _ en: String, _ symbol: String, size: PQRibbonItem.Size = .small,
                             _ entries: [PQMenuEntry]) -> PQRibbonItem {
        item(id, vi, en, symbol, size: size, chevron: true, .menu(entries))
    }

    private static func group(_ id: String, _ vi: String, _ en: String, _ items: [PQRibbonItem]) -> PQRibbonGroup {
        PQRibbonGroup(id: id, title: b(vi, en), items: items)
    }

    // MARK: - Menu dùng chung

    private static let dataTypeEntries: [PQMenuEntry] = MColumnTypeCatalog.orderedTypes.map { type in
        PQMenuEntry(title: MColumnTypeCatalog.title(for: type), target: .command(MColumnTypeCatalog.ribbonCommand(for: type)))
    } + [
        entry(.changeTypeUsingLocale, "Dùng thiết đặt vùng…", "Using Locale…", separator: true),
    ]

    private static let splitEntries: [PQMenuEntry] = [
        entry(.splitByDelimiter, "Theo dấu phân cách…", "By Delimiter…"),
        entry(.splitByNumberOfChars, "Theo số ký tự…", "By Number of Characters…"),
        entry(.splitByPositions, "Theo vị trí…", "By Positions…"),
        entry(.splitLowercaseToUppercase, "Từ chữ thường sang chữ hoa", "By Lowercase to Uppercase", separator: true),
        entry(.splitUppercaseToLowercase, "Từ chữ hoa sang chữ thường", "By Uppercase to Lowercase"),
        entry(.splitDigitToNonDigit, "Từ chữ số sang ký tự khác", "By Digit to Non-Digit"),
        entry(.splitNonDigitToDigit, "Từ ký tự khác sang chữ số", "By Non-Digit to Digit"),
    ]

    private static func extractEntries(adding: Bool) -> [PQMenuEntry] {
        [entry(adding ? .addExtractLength : .extractLength, "Độ dài (Length)", "Length"),
         entry(adding ? .addExtractFirstChars : .extractFirstChars, "Ký tự đầu…", "First Characters…"),
         entry(adding ? .addExtractLastChars : .extractLastChars, "Ký tự cuối…", "Last Characters…"),
         entry(adding ? .addExtractBeforeDelimiter : .extractBeforeDelimiter, "Trước dấu phân cách…", "Text Before Delimiter…", separator: true),
         entry(adding ? .addExtractAfterDelimiter : .extractAfterDelimiter, "Sau dấu phân cách…", "Text After Delimiter…"),
         entry(adding ? .addExtractBetweenDelimiters : .extractBetweenDelimiters, "Giữa 2 dấu phân cách…", "Text Between Delimiters…")]
    }

    private static func formatEntries(adding: Bool) -> [PQMenuEntry] {
        [entry(adding ? .addFormatLowercase : .formatLowercase, "chữ thường", "lowercase"),
         entry(adding ? .addFormatUppercase : .formatUppercase, "CHỮ HOA", "UPPERCASE"),
         entry(adding ? .addFormatCapitalizeEachWord : .formatCapitalizeEachWord, "Viết Hoa Mỗi Từ", "Capitalize Each Word"),
         entry(adding ? .addFormatTrim : .formatTrim, "Cắt khoảng trắng", "Trim"),
         entry(adding ? .addFormatClean : .formatClean, "Làm sạch", "Clean"),
         entry(adding ? .addFormatAddPrefix : .formatAddPrefix, "Thêm tiền tố…", "Add Prefix…", separator: true),
         entry(adding ? .addFormatAddSuffix : .formatAddSuffix, "Thêm hậu tố…", "Add Suffix…")]
    }

    private static func parseEntries(adding: Bool) -> [PQMenuEntry] {
        [entry(adding ? .addParseXML : .parseXML, "XML", "XML"),
         entry(adding ? .addParseJSON : .parseJSON, "JSON", "JSON")]
    }

    private static func dateEntries(adding: Bool) -> [PQMenuEntry] {
        var list: [PQMenuEntry] = [
            entry(adding ? .addDateAge : .dateAge, "Tuổi (Age)", "Age"),
            entry(adding ? .addDateOnly : .dateOnly, "Chỉ lấy ngày", "Date Only"),
            entry(adding ? .addDateParse : .dateParse, "Phân tích (Parse)", "Parse"),
            entry(adding ? .addDateCombineDateTime : .dateCombineDateTime, "Gộp ngày và giờ", "Combine Date and Time"),
            entry(adding ? .addDateYear : .dateYear, "Năm (Year)", "Year", separator: true),
            entry(adding ? .addDateStartOfYear : .dateStartOfYear, "Đầu năm (Start of Year)", "Start of Year"),
            entry(adding ? .addDateEndOfYear : .dateEndOfYear, "Cuối năm (End of Year)", "End of Year"),
            entry(adding ? .addDateMonth : .dateMonth, "Tháng (Month)", "Month", separator: true),
            entry(adding ? .addDateStartOfMonth : .dateStartOfMonth, "Đầu tháng (Start of Month)", "Start of Month"),
            entry(adding ? .addDateEndOfMonth : .dateEndOfMonth, "Cuối tháng (End of Month)", "End of Month"),
            entry(adding ? .addDateDaysInMonth : .dateDaysInMonth, "Số ngày trong tháng", "Days in Month"),
            entry(adding ? .addDateMonthName : .dateMonthName, "Tên tháng (Name of Month)", "Name of Month"),
            entry(adding ? .addDateQuarter : .dateQuarter, "Quý (Quarter of Year)", "Quarter of Year", separator: true),
            entry(adding ? .addDateStartOfQuarter : .dateStartOfQuarter, "Đầu quý (Start of Quarter)", "Start of Quarter"),
            entry(adding ? .addDateEndOfQuarter : .dateEndOfQuarter, "Cuối quý (End of Quarter)", "End of Quarter"),
            entry(adding ? .addDateWeekOfYear : .dateWeekOfYear, "Tuần trong năm", "Week of Year", separator: true),
            entry(adding ? .addDateWeekOfMonth : .dateWeekOfMonth, "Tuần trong tháng", "Week of Month"),
            entry(adding ? .addDateStartOfWeek : .dateStartOfWeek, "Đầu tuần (Start of Week)", "Start of Week"),
            entry(adding ? .addDateEndOfWeek : .dateEndOfWeek, "Cuối tuần (End of Week)", "End of Week"),
            entry(adding ? .addDateDay : .dateDay, "Ngày (Day)", "Day", separator: true),
            entry(adding ? .addDateDayOfWeek : .dateDayOfWeek, "Ngày trong tuần", "Day of Week"),
            entry(adding ? .addDateDayOfYear : .dateDayOfYear, "Ngày trong năm", "Day of Year"),
            entry(adding ? .addDateStartOfDay : .dateStartOfDay, "Đầu ngày (Start of Day)", "Start of Day"),
            entry(adding ? .addDateEndOfDay : .dateEndOfDay, "Cuối ngày (End of Day)", "End of Day"),
            entry(adding ? .addDateDayName : .dateDayName, "Tên thứ (Name of Day)", "Name of Day"),
        ]
        if adding {
            list.append(entry(.addDateSubtractDays, "Trừ số ngày", "Subtract Days", separator: true))
        } else {
            list.append(entry(.dateEarliest, "Sớm nhất (Earliest)", "Earliest", separator: true))
            list.append(entry(.dateLatest, "Muộn nhất (Latest)", "Latest"))
        }
        return list
    }

    private static func timeEntries(adding: Bool) -> [PQMenuEntry] {
        var list: [PQMenuEntry] = [
            entry(adding ? .addTimeOnly : .timeOnly, "Chỉ lấy giờ", "Time Only"),
            entry(adding ? .addTimeLocal : .timeLocal, "Giờ địa phương", "Local Time"),
            entry(adding ? .addTimeParse : .timeParse, "Phân tích (Parse)", "Parse"),
            entry(adding ? .addTimeCombineDateTime : .timeCombineDateTime, "Gộp ngày và giờ", "Combine Date and Time"),
            entry(adding ? .addTimeHour : .timeHour, "Giờ (Hour)", "Hour", separator: true),
            entry(adding ? .addTimeStartOfHour : .timeStartOfHour, "Đầu giờ (Start of Hour)", "Start of Hour"),
            entry(adding ? .addTimeEndOfHour : .timeEndOfHour, "Cuối giờ (End of Hour)", "End of Hour"),
            entry(adding ? .addTimeMinute : .timeMinute, "Phút (Minute)", "Minute", separator: true),
            entry(adding ? .addTimeSecond : .timeSecond, "Giây (Second)", "Second"),
        ]
        if adding {
            list.append(entry(.addTimeSubtract, "Trừ", "Subtract", separator: true))
        } else {
            list.append(entry(.timeEarliest, "Sớm nhất (Earliest)", "Earliest", separator: true))
            list.append(entry(.timeLatest, "Muộn nhất (Latest)", "Latest"))
        }
        return list
    }

    private static func durationEntries(adding: Bool) -> [PQMenuEntry] {
        var list: [PQMenuEntry] = [
            entry(adding ? .addDurDays : .durDays, "Ngày (Days)", "Days"),
            entry(adding ? .addDurHours : .durHours, "Giờ (Hours)", "Hours"),
            entry(adding ? .addDurMinutes : .durMinutes, "Phút (Minutes)", "Minutes"),
            entry(adding ? .addDurSeconds : .durSeconds, "Giây (Seconds)", "Seconds"),
            entry(adding ? .addDurTotalYears : .durTotalYears, "Tổng số năm", "Total Years", separator: true),
            entry(adding ? .addDurTotalDays : .durTotalDays, "Tổng số ngày", "Total Days"),
            entry(adding ? .addDurTotalHours : .durTotalHours, "Tổng số giờ", "Total Hours"),
            entry(adding ? .addDurTotalMinutes : .durTotalMinutes, "Tổng số phút", "Total Minutes"),
            entry(adding ? .addDurTotalSeconds : .durTotalSeconds, "Tổng số giây", "Total Seconds"),
            entry(adding ? .addDurMultiply : .durMultiply, "Nhân…", "Multiply…", separator: true),
            entry(adding ? .addDurDivide : .durDivide, "Chia…", "Divide…"),
        ]
        if adding {
            list.append(entry(.addDurSubtract, "Trừ", "Subtract", separator: true))
        } else {
            list.append(entry(.durSum, "Tổng (Sum)", "Sum", separator: true))
            list.append(entry(.durMin, "Nhỏ nhất (Minimum)", "Minimum"))
            list.append(entry(.durMax, "Lớn nhất (Maximum)", "Maximum"))
            list.append(entry(.durMedian, "Trung vị (Median)", "Median"))
            list.append(entry(.durAverage, "Trung bình (Average)", "Average"))
        }
        return list
    }

    private static func numberGroup(_ prefix: String, _ vi: String, _ en: String, adding: Bool) -> PQRibbonGroup {
        group("\(prefix).number", vi, en, [
            menu("\(prefix).statistics", "Thống kê", "Statistics", "sum", size: .large, [
                entry(adding ? .addStatSum : .statSum, "Tổng", "Sum"),
                entry(adding ? .addStatMin : .statMin, "Nhỏ nhất", "Minimum"),
                entry(adding ? .addStatMax : .statMax, "Lớn nhất", "Maximum"),
                entry(adding ? .addStatMedian : .statMedian, "Trung vị", "Median"),
                entry(adding ? .addStatAverage : .statAverage, "Trung bình", "Average"),
                entry(adding ? .addStatStdDev : .statStdDev, "Độ lệch chuẩn", "Standard Deviation"),
                entry(adding ? .addStatCount : .statCount, "Đếm giá trị", "Count Values", separator: true),
                entry(adding ? .addStatCountDistinct : .statCountDistinct, "Đếm giá trị phân biệt", "Count Distinct Values"),
            ]),
            menu("\(prefix).standard", "Cơ bản", "Standard", "plus.forwardslash.minus", size: .large, [
                entry(adding ? .addStdAdd : .stdAdd, "Cộng…", "Add…"),
                entry(adding ? .addStdMultiply : .stdMultiply, "Nhân…", "Multiply…"),
                entry(adding ? .addStdSubtract : .stdSubtract, "Trừ…", "Subtract…"),
                entry(adding ? .addStdDivide : .stdDivide, "Chia…", "Divide…"),
                entry(adding ? .addStdIntDivide : .stdIntDivide, "Chia lấy nguyên…", "Integer-Divide…"),
                entry(adding ? .addStdModulo : .stdModulo, "Chia lấy dư…", "Modulo…"),
                entry(adding ? .addStdPercentage : .stdPercentage, "Phần trăm…", "Percentage…", separator: true),
                entry(adding ? .addStdPercentOf : .stdPercentOf, "Phần trăm của…", "Percent Of…"),
            ]),
            menu("\(prefix).scientific", "Khoa học", "Scientific", "function", size: .large, [
                entry(adding ? .addSciAbs : .sciAbs, "Giá trị tuyệt đối", "Absolute Value"),
                entry(adding ? .addSciSqrt : .sciSqrt, "Căn bậc hai", "Square Root"),
                entry(adding ? .addSciSquare : .sciSquare, "Bình phương", "Square"),
                entry(adding ? .addSciCube : .sciCube, "Lập phương", "Cube"),
                entry(adding ? .addSciPower : .sciPower, "Luỹ thừa…", "Power…"),
                entry(adding ? .addSciExp : .sciExp, "Hàm mũ (e^x)", "Exponent", separator: true),
                entry(adding ? .addSciLog10 : .sciLog10, "Logarit cơ số 10", "Base-10"),
                entry(adding ? .addSciLn : .sciLn, "Logarit tự nhiên", "Natural"),
                entry(adding ? .addSciFactorial : .sciFactorial, "Giai thừa", "Factorial", separator: true),
            ]),
            menu("\(prefix).trigonometry", "Lượng giác", "Trigonometry", "triangle", [
                entry(adding ? .addTrigSin : .trigSin, "Sin", "Sine"),
                entry(adding ? .addTrigCos : .trigCos, "Cos", "Cosine"),
                entry(adding ? .addTrigTan : .trigTan, "Tan", "Tangent"),
                entry(adding ? .addTrigAsin : .trigAsin, "Arcsin", "Arcsine", separator: true),
                entry(adding ? .addTrigAcos : .trigAcos, "Arccos", "Arccosine"),
                entry(adding ? .addTrigAtan : .trigAtan, "Arctan", "Arctangent"),
            ]),
            menu("\(prefix).rounding", "Làm tròn", "Rounding", "circle.dashed", [
                entry(adding ? .addRoundUp : .roundUp, "Làm tròn lên", "Round Up"),
                entry(adding ? .addRoundDown : .roundDown, "Làm tròn xuống", "Round Down"),
                entry(adding ? .addRoundDigits : .roundDigits, "Làm tròn…", "Round…"),
            ]),
            menu("\(prefix).information", "Thông tin", "Information", "info.circle", [
                entry(adding ? .addInfoIsEven : .infoIsEven, "Là số chẵn", "Is Even"),
                entry(adding ? .addInfoIsOdd : .infoIsOdd, "Là số lẻ", "Is Odd"),
                entry(adding ? .addInfoSign : .infoSign, "Dấu (Sign)", "Sign"),
            ]),
        ])
    }

    private static func dateTimeGroup(_ prefix: String, _ vi: String, _ en: String, adding: Bool) -> PQRibbonGroup {
        group("\(prefix).datetime", vi, en, [
            menu("\(prefix).date", "Ngày", "Date", "calendar", size: .large, dateEntries(adding: adding)),
            menu("\(prefix).time", "Giờ", "Time", "clock", size: .large, timeEntries(adding: adding)),
            menu("\(prefix).duration", "Khoảng thời gian", "Duration", "stopwatch", size: .large, durationEntries(adding: adding)),
        ])
    }

    // MARK: - Home

    private static var home: [PQRibbonGroup] {
        [
            group("home.close", "Đóng", "Close", [
                item("home.closeApply", "Đóng và áp dụng", "Close & Apply", "checkmark.circle", size: .large, chevron: true,
                     .split(.action(.closeAndApply), [action(.closeAndApply, "Đóng và áp dụng", "Close & Apply"),
                                                      action(.apply, "Áp dụng", "Apply"), action(.close, "Đóng", "Close")])),
            ]),
            group("home.newQuery", "Truy vấn mới", "New Query", [
                menu("home.newSource", "Nguồn mới", "New Source", "doc.badge.plus", size: .large, [
                    action(.newSource, "Tệp / Cơ sở dữ liệu…", "File / Database…"),
                    action(.newFolderSource, "Thư mục…", "Folder…"),
                    PQMenuEntry(title: b("Truy vấn trống", "Blank Query"), target: .action(.newBlankQuery), separatorBefore: true),
                ]),
                item("home.recentSources", "Nguồn gần đây", "Recent Sources", "clock.arrow.circlepath", size: .large, chevron: true,
                     .button(.action(.recentSources))),
                item("home.enterData", "Nhập dữ liệu", "Enter Data", "tablecells.badge.ellipsis", size: .large,
                     .button(.action(.enterData))),
            ]),
            group("home.dataSources", "Nguồn dữ liệu", "Data Sources", [
                item("home.dataSourceSettings", "Cài đặt nguồn dữ liệu", "Data source settings", "gearshape", size: .large,
                     .button(.action(.dataSourceSettings))),
            ]),
            group("home.parameters", "Tham số", "Parameters", [
                menu("home.manageParameters", "Quản lý tham số", "Manage Parameters", "slider.horizontal.3", size: .large, [
                    action(.manageParameters, "Quản lý tham số…", "Manage Parameters…"),
                    action(.newParameter, "Tham số mới…", "New Parameter…"),
                ]),
            ]),
            group("home.outputData", "Dữ liệu ra", "Output Data", [
                item("home.exportResults", "Xuất kết quả truy vấn", "Export query results", "square.and.arrow.up", size: .large,
                     .button(.action(.exportResults))),
            ]),
            group("home.query", "Truy vấn", "Query", [
                item("home.refreshPreview", "Làm mới xem trước", "Refresh Preview", "arrow.clockwise", size: .large, .button(.action(.refreshPreview))),
                item("home.properties", "Thuộc tính", "Properties", "list.bullet.rectangle", .button(.action(.properties))),
                item("home.advancedEditor", "Trình soạn thảo nâng cao", "Advanced Editor", "curlybraces", .button(.action(.advancedEditor))),
                menu("home.manage", "Quản lý", "Manage", "tablecells", [
                    action(.deleteQuery, "Xoá", "Delete"),
                    action(.duplicateQuery, "Nhân bản", "Duplicate"),
                    action(.referenceQuery, "Tham chiếu", "Reference"),
                    PQMenuEntry(title: b("Truy vấn trống mới", "New Blank Query"), target: .action(.newBlankQuery), separatorBefore: true),
                ]),
            ]),
            group("home.manageColumns", "Quản lý cột", "Manage Columns", [
                item("home.chooseColumns", "Chọn cột", "Choose Columns", "rectangle.grid.1x2", size: .large, .button(.command(.chooseColumns))),
                item("home.removeColumns", "Xoá cột", "Remove Columns", "xmark.bin", size: .large, .button(.command(.removeColumns))),
            ]),
            group("home.reduceRows", "Giảm dòng", "Reduce Rows", [
                menu("home.keepRows", "Giữ dòng", "Keep Rows", "arrow.up.to.line", size: .large, [
                    entry(.keepTopRows, "Giữ N dòng đầu…", "Keep Top Rows…"),
                    entry(.keepBottomRows, "Giữ N dòng cuối…", "Keep Bottom Rows…"),
                    entry(.keepRowRange, "Giữ một khoảng dòng…", "Keep Range of Rows…"),
                    entry(.keepDuplicates, "Giữ dòng trùng", "Keep Duplicates", separator: true),
                    entry(.keepErrorRows, "Giữ dòng lỗi", "Keep Errors"),
                    entry(.filterEquals, "Lọc theo giá trị…", "Filter Rows…", separator: true),
                ]),
                menu("home.removeRows", "Xoá dòng", "Remove Rows", "arrow.down.to.line", size: .large, [
                    entry(.removeTopRows, "Xoá N dòng đầu…", "Remove Top Rows…"),
                    entry(.removeBottomRows, "Xoá N dòng cuối…", "Remove Bottom Rows…"),
                    entry(.removeAlternateRows, "Xoá dòng xen kẽ…", "Remove Alternate Rows…"),
                    entry(.removeDuplicates, "Xoá dòng trùng", "Remove Duplicates", separator: true),
                    entry(.removeBlankRows, "Xoá dòng trống", "Remove Blank Rows"),
                    entry(.removeErrorRows, "Xoá dòng lỗi", "Remove Errors"),
                ]),
            ]),
            group("home.sort", "Sắp xếp", "Sort", [
                item("home.sortAscending", "Sắp xếp tăng dần", "Sort Ascending", "arrow.up", size: .iconOnly, .button(.command(.sortAscending))),
                item("home.sortDescending", "Sắp xếp giảm dần", "Sort Descending", "arrow.down", size: .iconOnly, .button(.command(.sortDescending))),
            ]),
            group("home.transform", "Chuyển đổi", "Transform", [
                menu("home.splitColumn", "Tách cột", "Split Column", "rectangle.split.2x1", size: .large, splitEntries),
                item("home.groupBy", "Nhóm theo", "Group By", "rectangle.3.group", size: .large, .button(.command(.groupByCount))),
                menu("home.dataType", "Kiểu dữ liệu", "Data Type", "number", dataTypeEntries),
                item("home.promoteHeaders", "Dùng dòng đầu làm tiêu đề", "Use First Row as Headers", "tablecells.fill",
                     .button(.command(.promoteHeaders))),
                item("home.replaceValues", "Thay giá trị", "Replace Values", "arrow.triangle.2.circlepath", .button(.command(.replaceValue))),
            ]),
            group("home.combine", "Kết hợp", "Combine", [
                menu("home.merge", "Gộp truy vấn", "Merge Queries", "arrow.triangle.merge", [
                    action(.merge, "Gộp truy vấn", "Merge Queries"),
                    action(.mergeAsNew, "Gộp thành truy vấn mới", "Merge Queries as New"),
                ]),
                menu("home.append", "Nối truy vấn", "Append Queries", "arrow.triangle.pull", [
                    action(.append, "Nối truy vấn", "Append Queries"),
                    action(.appendAsNew, "Nối thành truy vấn mới", "Append Queries as New"),
                ]),
                item("home.combineFiles", "Gộp tệp", "Combine Files", "doc.on.doc",
                     .button(.action(.combineFiles))),
            ]),
        ]
    }

    // MARK: - Transform

    private static var transform: [PQRibbonGroup] {
        [
            group("transform.table", "Bảng", "Table", [
                item("transform.groupBy", "Nhóm theo", "Group By", "rectangle.3.group", size: .large, .button(.command(.groupByCount))),
                item("transform.promoteHeaders", "Dùng dòng đầu làm tiêu đề", "Use First Row as Headers", "tablecells.fill", size: .large,
                     .button(.command(.promoteHeaders))),
                item("transform.transpose", "Hoán vị", "Transpose", "arrow.triangle.swap", .button(.command(.transpose))),
                item("transform.reverseRows", "Đảo thứ tự dòng", "Reverse Rows", "arrow.up.arrow.down", .button(.command(.reverseRows))),
                item("transform.countRows", "Đếm dòng", "Count Rows", "number.square", .button(.command(.countRows))),
            ]),
            group("transform.anyColumn", "Cột bất kỳ", "Any Column", [
                menu("transform.dataType", "Kiểu dữ liệu", "Data Type", "number", dataTypeEntries),
                item("transform.detectType", "Tự nhận kiểu", "Detect Data Type", "wand.and.stars", .button(.action(.detectDataType))),
                item("transform.rename", "Đổi tên", "Rename", "character.cursor.ibeam", .button(.action(.renameSelectedColumn))),
                menu("transform.replaceValues", "Thay giá trị", "Replace Values", "arrow.triangle.2.circlepath", [
                    entry(.replaceValue, "Thay giá trị…", "Replace Values…"), entry(.replaceErrors, "Thay lỗi…", "Replace Errors…"),
                ]),
                menu("transform.fill", "Điền", "Fill", "arrow.down.to.line.compact", [
                    entry(.fillDown, "Điền xuống", "Fill Down"), entry(.fillUp, "Điền lên", "Fill Up"),
                ]),
                item("transform.pivot", "Xoay cột", "Pivot Column", "tablecells", .button(.command(.pivot))),
                menu("transform.unpivot", "Bỏ xoay cột", "Unpivot Columns", "tablecells.badge.ellipsis", [
                    entry(.unpivotColumns, "Bỏ xoay cột", "Unpivot Columns"),
                    entry(.unpivotOtherColumns, "Bỏ xoay các cột khác", "Unpivot Other Columns"),
                    entry(.unpivotSelectedColumns, "Chỉ bỏ xoay cột đã chọn", "Unpivot Only Selected Columns"),
                ]),
                menu("transform.move", "Di chuyển", "Move", "arrow.left.arrow.right", [
                    entry(.moveLeft, "Sang trái", "Left"), entry(.moveRight, "Sang phải", "Right"),
                    entry(.moveToBeginning, "Về đầu", "To Beginning"), entry(.moveToEnd, "Về cuối", "To End"),
                ]),
                item("transform.convertToList", "Chuyển thành danh sách", "Convert to List", "list.bullet", .button(.command(.convertToList))),
            ]),
            group("transform.textColumn", "Cột văn bản", "Text Column", [
                menu("transform.splitColumn", "Tách cột", "Split Column", "rectangle.split.2x1", size: .large, splitEntries),
                menu("transform.format", "Định dạng", "Format", "textformat", size: .large, formatEntries(adding: false)),
                item("transform.mergeColumns", "Gộp cột", "Merge Columns", "arrow.triangle.merge", .button(.command(.mergeColumns))),
                menu("transform.extract", "Trích xuất", "Extract", "scissors", extractEntries(adding: false)),
                menu("transform.parse", "Phân tích", "Parse", "textformat.abc", parseEntries(adding: false)),
            ]),
            numberGroup("transform", "Cột số", "Number Column", adding: false),
            dateTimeGroup("transform", "Cột ngày & giờ", "Date & Time Column", adding: false),
            group("transform.scripts", "Tập lệnh", "Scripts", [
                item("transform.runRScript", "Chạy mã R", "Run R script", "r.square", size: .large, .button(.action(.runRScript))),
                item("transform.runPythonScript", "Chạy mã Python", "Run Python script", "p.square", size: .large, .button(.action(.runPythonScript))),
            ]),
        ]
    }

    // MARK: - Add Column

    private static var addColumn: [PQRibbonGroup] {
        [
            group("add.general", "Chung", "General", [
                menu("add.fromExamples", "Cột từ ví dụ", "Column From Examples", "wand.and.stars", size: .large, [
                    action(.columnFromExamplesAll, "Từ mọi cột", "From All Columns"),
                    action(.columnFromExamplesSelection, "Từ cột đã chọn", "From Selection"),
                ]),
                item("add.customColumn", "Cột tuỳ chỉnh", "Custom Column", "plus.rectangle", size: .large, .button(.command(.addCustomColumn))),
                item("add.invokeFunction", "Gọi hàm tuỳ chỉnh", "Invoke Custom Function", "function", size: .large, .button(.action(.invokeCustomFunction))),
                item("add.conditionalColumn", "Cột điều kiện", "Conditional Column", "arrow.triangle.branch", .button(.action(.conditionalColumn))),
                menu("add.indexColumn", "Cột chỉ mục", "Index Column", "list.number", [
                    entry(.addIndexColumnFrom0, "Từ 0", "From 0"),
                    entry(.addIndexColumnFrom1, "Từ 1", "From 1"),
                    entry(.addIndexColumnCustom, "Tuỳ chỉnh…", "Custom…", separator: true),
                ]),
                item("add.duplicateColumn", "Nhân đôi cột", "Duplicate Column", "plus.square.on.square", .button(.command(.duplicateColumn))),
            ]),
            group("add.text", "Chung", "General", [
                menu("add.format", "Định dạng", "Format", "textformat", size: .large, formatEntries(adding: true)),
                item("add.mergeColumns", "Gộp cột", "Merge Columns", "arrow.triangle.merge", .button(.command(.addMergeColumns))),
                menu("add.extract", "Trích xuất", "Extract", "scissors", extractEntries(adding: true)),
                menu("add.parse", "Phân tích", "Parse", "textformat.abc", parseEntries(adding: true)),
            ]),
            numberGroup("add", "Từ cột số", "From Number", adding: true),
            dateTimeGroup("add", "Từ ngày & giờ", "From Date & Time", adding: true),
        ]
    }

    // MARK: - View

    private static var view: [PQRibbonGroup] {
        func check(_ toggle: PQViewToggle, _ vi: String, _ en: String) -> PQRibbonItem {
            item("view.\(toggle.rawValue)", vi, en, "checkmark.square", size: .checkbox, .toggle(toggle))
        }
        return [
            group("view.layout", "Bố cục", "Layout", [
                check(.querySettings, "Cài đặt truy vấn", "Query Settings"), check(.formulaBar, "Thanh công thức", "Formula Bar"),
            ]),
            group("view.dataPreview", "Xem trước dữ liệu", "Data Preview", [
                check(.monospaced, "Chữ đều nét", "Monospaced"), check(.showWhitespace, "Hiện khoảng trắng", "Show whitespace"),
                check(.columnQuality, "Chất lượng cột", "Column quality"), check(.columnDistribution, "Phân bố cột", "Column distribution"),
                check(.columnProfile, "Hồ sơ cột", "Column profile"),
            ]),
            group("view.parameters", "Tham số", "Parameters", [
                check(.alwaysAllow, "Luôn cho phép", "Always allow"),
            ]),
            group("view.columns", "Cột", "Columns", [
                item("view.goToColumn", "Đi tới cột", "Go to Column", "tablecells", size: .large, .button(.action(.goToColumn))),
            ]),
            group("view.advanced", "Nâng cao", "Advanced", [
                item("view.advancedEditor", "Trình soạn thảo nâng cao", "Advanced Editor", "curlybraces", size: .large,
                     .button(.action(.advancedEditor))),
            ]),
            group("view.dependencies", "Phụ thuộc", "Dependencies", [
                item("view.queryDependencies", "Phụ thuộc truy vấn", "Query Dependencies", "point.3.connected.trianglepath.dotted", size: .large,
                     .button(.action(.dependencies))),
            ]),
        ]
    }

    // MARK: - Tools

    private static var tools: [PQRibbonGroup] {
        [
            group("tools.step", "Chẩn đoán bước", "Step Diagnostics", [
                item("tools.diagnoseStep", "Chẩn đoán bước", "Diagnose Step", "waveform.path.ecg", size: .large,
                     .button(.action(.diagnoseStep))),
            ]),
            group("tools.session", "Chẩn đoán phiên", "Session Diagnostics", [
                item("tools.startDiagnostics", "Bắt đầu chẩn đoán", "Start Diagnostics", "record.circle", size: .large,
                     .button(.action(.startDiagnostics))),
                item("tools.stopDiagnostics", "Dừng chẩn đoán", "Stop Diagnostics", "stop.circle", size: .large,
                     .button(.action(.stopDiagnostics))),
            ]),
            group("tools.options", "Tuỳ chọn chẩn đoán", "Diagnostic Options", [
                item("tools.diagnosticOptions", "Tuỳ chọn chẩn đoán", "Diagnostic Options", "gearshape", size: .large,
                     .button(.action(.diagnosticOptions))),
            ]),
        ]
    }
}
