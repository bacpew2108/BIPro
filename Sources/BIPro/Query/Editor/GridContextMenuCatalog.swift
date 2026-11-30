import ColumnStore
import Foundation
import MEngine

enum GridMenuSheet: Equatable, Sendable {
    case groupBy
    case customColumn
    case merge
    case append
}

enum GridMenuAction: Equatable, Sendable {
    case step(StepCommand)
    case popover(QueryRibbonCommand, initialReplaceOld: String? = nil)
    case sheet(GridMenuSheet)
    case renameColumn(String)
    case copyColumns([String])
    case copyCell(row: Int, column: String)
    case copyTable
    case addQueryFromDrillDown(column: String, row: Int?)
    case openFilterRows(column: String, op: FilterOperator, secondOp: FilterOperator? = nil)
    case submenu([GridMenuItem])
}

struct GridMenuItem: Identifiable, Equatable, Sendable {
    let id: String
    let title: Bilingual
    let action: GridMenuAction
    let isEnabled: Bool
    let disabledReason: Bilingual?
    let separatorBefore: Bool

    init(
        id: String,
        title: Bilingual,
        action: GridMenuAction,
        isEnabled: Bool = true,
        disabledReason: Bilingual? = nil,
        separatorBefore: Bool = false
    ) {
        self.id = id
        self.title = title
        self.action = action
        self.isEnabled = isEnabled
        self.disabledReason = disabledReason
        self.separatorBefore = separatorBefore
    }
}

/// Khai báo bằng dữ liệu cho menu chuột phải tiêu đề cột (K2-B01), menu ô (K2-B02),
/// nút góc bảng (K2-B03) và menu biểu tượng kiểu cột (K2-B04).
enum GridContextMenuCatalog {
    private static func b(_ vi: String, _ en: String) -> Bilingual { Bilingual(vi: vi, en: en) }

    // MARK: - K2-B04: Menu biểu tượng kiểu ở đầu tiêu đề cột

    static func typeIconMenu(for column: String) -> [GridMenuItem] {
        changeTypeEntries(for: [column])
    }

    private static func changeTypeEntries(for columns: [String]) -> [GridMenuItem] {
        var entries: [GridMenuItem] = MColumnTypeCatalog.orderedTypes.map { type in
            GridMenuItem(
                id: "changeType.\(MColumnTypeCatalog.idSuffix(for: type))",
                title: MColumnTypeCatalog.title(for: type),
                action: .step(.changeType(columns.map { ColumnTypeChange(column: $0, type: type) })),
                isEnabled: !columns.isEmpty
            )
        }
        entries.append(GridMenuItem(
            id: "changeType.usingLocale",
            title: b("Dùng thiết đặt vùng…", "Using Locale…"),
            action: .popover(.changeTypeUsingLocale),
            isEnabled: !columns.isEmpty,
            separatorBefore: true
        ))
        return entries
    }

    // MARK: - K2-B01: Menu chuột phải tiêu đề cột (một và nhiều cột)

    static func headerMenu(clickedColumn: String, context: QueryRibbonContext) -> [GridMenuItem] {
        let isMulti = context.selectedColumns.count > 1 && context.selectedColumns.contains(clickedColumn)
        let selectedSet = Set(isMulti ? context.selectedColumns : [clickedColumn])
        let targetColumns = context.allColumns.filter { selectedSet.contains($0) }
        let columns = targetColumns.isEmpty ? [clickedColumn] : targetColumns

        var effectiveContext = context
        effectiveContext.selectedColumns = columns

        let allColumnsCount = context.allColumns.count
        let canRemoveOthers = columns.count < allColumnsCount && !columns.isEmpty

        let fillSubmenu = GridMenuItem(
            id: "fill",
            title: b("Điền", "Fill"),
            action: .submenu([
                GridMenuItem(id: "fill.down", title: b("Xuống", "Down"), action: .step(.fillDown(columns))),
                GridMenuItem(id: "fill.up", title: b("Lên", "Up"), action: .step(.fillUp(columns))),
            ])
        )

        let changeTypeSubmenu = GridMenuItem(
            id: "changeType",
            title: b("Đổi kiểu", "Change Type"),
            action: .submenu(changeTypeEntries(for: columns)),
            separatorBefore: true
        )

        let transformSubmenu = buildTransformSubmenu(columns: columns, context: effectiveContext)
        let moveSubmenu = buildMoveSubmenu(context: effectiveContext)

        let unpivotItems = buildUnpivotItems(context: effectiveContext)

        if isMulti {
            // Khớp thứ tự quan sát W0 cho menu nhiều cột (menu-nhieu-cot.png)
            // V-9: chọn toàn cột Binary thì Desktop cũng không có Replace Values.
            let allBinary = columns.allSatisfy { context.columnSourceTypes[$0] == .binary }
            // V-15 + K3-02: nhóm | Merge Columns, Sum, Product | Group By (separator trước Merge Columns).
            let arithmetic = effectiveContext.allNumbers(columns) ? [
                combineItem(id: "sum", title: b("Tổng", "Sum"), columns: columns, product: false, context: context, separatorBefore: false),
                combineItem(id: "product", title: b("Tích", "Product"), columns: columns, product: true, context: context),
            ] : []
            let items = [
                GridMenuItem(id: "copy", title: b("Sao chép", "Copy"), action: .copyColumns(columns)),
                GridMenuItem(id: "remove", title: b("Xoá cột", "Remove Columns"), action: .step(.removeColumns(columns)), separatorBefore: true),
                GridMenuItem(
                    id: "removeOtherColumns",
                    title: b("Xoá các cột khác", "Remove Other Columns"),
                    action: .step(.selectColumns(columns)),
                    isEnabled: canRemoveOthers,
                    disabledReason: canRemoveOthers ? nil : b("Đã chọn toàn bộ cột của bảng", "All columns are already selected")
                ),
                GridMenuItem(id: "removeDuplicates", title: b("Xoá dòng trùng", "Remove Duplicates"), action: .step(.removeDuplicates(columns)), separatorBefore: true),
                GridMenuItem(id: "removeErrors", title: b("Xoá dòng lỗi", "Remove Errors"), action: .step(.removeErrorRows(columns))),
                // V-8, V-14: Desktop cho Replace Values cả khi cột khác kiểu, và không có Replace Errors ở menu nhiều cột.
                GridMenuItem(id: "replaceValues", title: b("Thay giá trị…", "Replace Values…"), action: .popover(.replaceValue)),
                fillSubmenu,
                changeTypeSubmenu,
                transformSubmenu,
                GridMenuItem(id: "mergeColumns", title: b("Gộp cột…", "Merge Columns…"), action: .popover(.mergeColumns), separatorBefore: true),
            ] + arithmetic + [
                GridMenuItem(id: "groupBy", title: b("Nhóm theo…", "Group By…"), action: .sheet(.groupBy), separatorBefore: true),
            ] + unpivotItems + [moveSubmenu]
            return allBinary ? items.filter { $0.id != "replaceValues" } : items
        } else {
            let col = columns[0]
            let duplicateName = StepFactory.uniqueName("\(col) - Copy", existing: Set(context.allColumns))
            let isText = context.columnTypes[col] == .string
            let splitSubmenu = buildSplitSubmenu(column: col, isText: isText, context: effectiveContext)

            // Khớp thứ tự quan sát W0 cho menu một cột (menu-cot.png)
            return [
                GridMenuItem(id: "copy", title: b("Sao chép", "Copy"), action: .copyColumns([col])),
                GridMenuItem(id: "remove", title: b("Xoá", "Remove"), action: .step(.removeColumns([col])), separatorBefore: true),
                GridMenuItem(
                    id: "removeOtherColumns",
                    title: b("Xoá các cột khác", "Remove Other Columns"),
                    action: .step(.selectColumns([col])),
                    isEnabled: canRemoveOthers,
                    disabledReason: canRemoveOthers ? nil : b("Bảng chỉ có một cột", "Table has only one column")
                ),
                GridMenuItem(id: "duplicate", title: b("Nhân đôi cột", "Duplicate Column"), action: .step(.duplicateColumn(column: col, newName: duplicateName))),
                GridMenuItem(id: "removeDuplicates", title: b("Xoá dòng trùng", "Remove Duplicates"), action: .step(.removeDuplicates([col])), separatorBefore: true),
                GridMenuItem(id: "removeErrors", title: b("Xoá dòng lỗi", "Remove Errors"), action: .step(.removeErrorRows([col]))),
                changeTypeSubmenu,
                transformSubmenu,
            ] + replaceItems(isBinary: context.columnSourceTypes[col] == .binary) + [
                splitSubmenu,
                GridMenuItem(id: "groupBy", title: b("Nhóm theo…", "Group By…"), action: .sheet(.groupBy)),
                fillSubmenu,
            ] + unpivotItems + [
                GridMenuItem(id: "rename", title: b("Đổi tên…", "Rename…"), action: .renameColumn(col), separatorBefore: true),
                moveSubmenu,
                GridMenuItem(id: "drillDown", title: b("Đi sâu vào cột", "Drill Down"), action: .step(.drillDown(column: col, row: nil)), separatorBefore: true),
                GridMenuItem(id: "addAsNewQuery", title: b("Thêm làm truy vấn mới", "Add as New Query"), action: .addQueryFromDrillDown(column: col, row: nil)),
            ]
        }
    }

    private static func combineItem(id: String, title: Bilingual, columns: [String], product: Bool, context: QueryRibbonContext,
                                    separatorBefore: Bool = false) -> GridMenuItem {
        let name = StepFactory.uniqueName(product ? "Multiplication" : "Addition", existing: Set(context.allColumns))
        return GridMenuItem(id: id, title: title, action: .step(.combineNumbers(columns: columns, product: product, name: name)),
                            separatorBefore: separatorBefore)
    }

    /// V-9: Desktop không đặt Replace Values trong menu của cột Binary.
    private static func replaceItems(isBinary: Bool) -> [GridMenuItem] {
        let values = GridMenuItem(id: "replaceValues", title: b("Thay giá trị…", "Replace Values…"), action: .popover(.replaceValue), separatorBefore: true)
        let errors = GridMenuItem(id: "replaceErrors", title: b("Thay lỗi…", "Replace Errors…"), action: .popover(.replaceErrors), separatorBefore: isBinary)
        return isBinary ? [errors] : [values, errors]
    }

    private static func buildTransformSubmenu(columns: [String], context: QueryRibbonContext) -> GridMenuItem {
        let allText = !columns.isEmpty && columns.allSatisfy { context.isPlainText($0) }
        if allText {
            var children: [GridMenuItem] = [
                GridMenuItem(id: "transform.lowercase", title: b("chữ thường", "lowercase"), action: .step(.format(.lowercase, columns: columns))),
                GridMenuItem(id: "transform.uppercase", title: b("CHỮ HOA", "UPPERCASE"), action: .step(.format(.uppercase, columns: columns))),
                GridMenuItem(id: "transform.capitalizeEachWord", title: b("Viết Hoa Mỗi Từ", "Capitalize Each Word"), action: .step(.format(.capitalizeEachWord, columns: columns))),
                GridMenuItem(id: "transform.trim", title: b("Cắt khoảng trắng", "Trim"), action: .step(.format(.trim, columns: columns)), separatorBefore: true),
                GridMenuItem(id: "transform.clean", title: b("Làm sạch", "Clean"), action: .step(.format(.clean, columns: columns))),
            ]
            if columns.count == 1 {
                children.append(GridMenuItem(
                    id: "transform.length",
                    title: b("Độ dài (Length)", "Length"),
                    action: .step(.extractText(column: columns[0], kind: .length, newColumnName: nil)),
                    separatorBefore: true
                ))
                children.append(GridMenuItem(
                    id: "transform.addPrefix",
                    title: b("Thêm tiền tố…", "Add Prefix…"),
                    action: .popover(.formatAddPrefix)
                ))
                children.append(GridMenuItem(
                    id: "transform.addSuffix",
                    title: b("Thêm hậu tố…", "Add Suffix…"),
                    action: .popover(.formatAddSuffix)
                ))
            }
            children.append(GridMenuItem(
                id: "transform.parseJSON",
                title: b("Phân tích JSON", "JSON"),
                action: .step(.parse(columns: columns, kind: .json, output: .replace)),
                separatorBefore: true
            ))
            children.append(GridMenuItem(
                id: "transform.parseXML",
                title: b("Phân tích XML", "XML"),
                action: .step(.parse(columns: columns, kind: .xml, output: .replace))
            ))
            return GridMenuItem(id: "transform", title: b("Chuyển đổi", "Transform"), action: .submenu(children))
        }
        if context.allNumbers(columns) {
            let roundSubmenu = GridMenuItem(
                id: "transform.round",
                title: b("Làm tròn", "Round"),
                action: .submenu([
                    GridMenuItem(id: "transform.roundUp", title: b("Làm tròn lên", "Round Up"), action: .step(.numberUnary(columns: columns, operation: .roundUp, output: .replace))),
                    GridMenuItem(id: "transform.roundDown", title: b("Làm tròn xuống", "Round Down"), action: .step(.numberUnary(columns: columns, operation: .roundDown, output: .replace))),
                    GridMenuItem(id: "transform.roundDigits", title: b("Làm tròn…", "Round…"), action: .popover(.roundDigits)),
                ])
            )
            var children: [GridMenuItem] = [
                roundSubmenu,
                GridMenuItem(id: "transform.abs", title: b("Giá trị tuyệt đối", "Absolute Value"), action: .step(.numberUnary(columns: columns, operation: .absolute, output: .replace)), separatorBefore: true),
                GridMenuItem(id: "transform.square", title: b("Bình phương", "Square"), action: .step(.numberUnary(columns: columns, operation: .square, output: .replace))),
                GridMenuItem(id: "transform.cube", title: b("Lập phương", "Cube"), action: .step(.numberUnary(columns: columns, operation: .cube, output: .replace))),
                GridMenuItem(id: "transform.sqrt", title: b("Căn bậc hai", "Square Root"), action: .step(.numberUnary(columns: columns, operation: .squareRoot, output: .replace))),
                GridMenuItem(id: "transform.power", title: b("Luỹ thừa…", "Power…"), action: .popover(.sciPower)),
                GridMenuItem(id: "transform.sign", title: b("Dấu (Sign)", "Sign"), action: .step(.numberUnary(columns: columns, operation: .sign, output: .replace)), separatorBefore: true),
                GridMenuItem(id: "transform.isEven", title: b("Là số chẵn", "Is Even"), action: .step(.numberUnary(columns: columns, operation: .isEven, output: .replace))),
                GridMenuItem(id: "transform.isOdd", title: b("Là số lẻ", "Is Odd"), action: .step(.numberUnary(columns: columns, operation: .isOdd, output: .replace))),
            ]
            if columns.count == 1 {
                children.append(GridMenuItem(id: "transform.stdAdd", title: b("Cộng…", "Add…"), action: .popover(.stdAdd), separatorBefore: true))
                children.append(GridMenuItem(id: "transform.stdSubtract", title: b("Trừ…", "Subtract…"), action: .popover(.stdSubtract)))
                children.append(GridMenuItem(id: "transform.stdMultiply", title: b("Nhân…", "Multiply…"), action: .popover(.stdMultiply)))
                children.append(GridMenuItem(id: "transform.stdDivide", title: b("Chia…", "Divide…"), action: .popover(.stdDivide)))
            }
            return GridMenuItem(id: "transform", title: b("Chuyển đổi", "Transform"), action: .submenu(children))
        }
        if let pair = context.dateAndTimePair(columns) {
            let remaining = context.allColumns.filter { $0 != pair.date && $0 != pair.time }
            let outputName = PQColumnNaming.unique("Merged", existing: remaining)
            return GridMenuItem(
                id: "transform",
                title: b("Chuyển đổi", "Transform"),
                action: .submenu([
                    GridMenuItem(
                        id: "transform.combineDateTime",
                        title: b("Gộp ngày và giờ", "Combine Date and Time"),
                        action: .step(.combineDateAndTime(dateColumn: pair.date, timeColumn: pair.time, output: .replace, outputName: outputName))
                    ),
                ])
            )
        }
        if columns.count == 1, let col = columns.first, context.isDateLike(col) {
            let sourceType = context.resolvedMColumnType(of: col)
            func dateItem(_ id: String, _ kind: DateExtractKind, _ vi: String, _ en: String, passSource: Bool = false, sep: Bool = false) -> GridMenuItem {
                GridMenuItem(
                    id: "transform.\(id)",
                    title: b(vi, en),
                    action: .step(.extractDate(column: col, kind: kind, newColumnName: nil, sourceType: passSource ? sourceType : nil)),
                    separatorBefore: sep
                )
            }
            var children: [GridMenuItem] = [
                dateItem("dateOnly", .dateOnly, "Chỉ lấy ngày", "Date Only", passSource: true),
                GridMenuItem(id: "transform.yearGroup", title: b("Năm", "Year"), action: .submenu([
                    dateItem("dateYear", .year, "Năm (Year)", "Year"),
                    dateItem("dateStartOfYear", .startOfYear, "Đầu năm (Start of Year)", "Start of Year"),
                    dateItem("dateEndOfYear", .endOfYear, "Cuối năm (End of Year)", "End of Year"),
                ]), separatorBefore: true),
                GridMenuItem(id: "transform.monthGroup", title: b("Tháng", "Month"), action: .submenu([
                    dateItem("dateMonth", .month, "Tháng (Month)", "Month"),
                    dateItem("dateStartOfMonth", .startOfMonth, "Đầu tháng (Start of Month)", "Start of Month"),
                    dateItem("dateEndOfMonth", .endOfMonth, "Cuối tháng (End of Month)", "End of Month"),
                    dateItem("dateDaysInMonth", .daysInMonth, "Số ngày trong tháng", "Days in Month"),
                    dateItem("dateMonthName", .monthName, "Tên tháng (Name of Month)", "Name of Month"),
                ])),
                GridMenuItem(id: "transform.quarterGroup", title: b("Quý", "Quarter"), action: .submenu([
                    dateItem("dateQuarter", .quarter, "Quý (Quarter)", "Quarter"),
                    dateItem("dateStartOfQuarter", .startOfQuarter, "Đầu quý (Start of Quarter)", "Start of Quarter"),
                    dateItem("dateEndOfQuarter", .endOfQuarter, "Cuối quý (End of Quarter)", "End of Quarter"),
                ])),
                GridMenuItem(id: "transform.weekGroup", title: b("Tuần", "Week"), action: .submenu([
                    dateItem("dateWeekOfYear", .weekOfYear, "Tuần trong năm", "Week of Year"),
                    dateItem("dateWeekOfMonth", .weekOfMonth, "Tuần trong tháng", "Week of Month"),
                    dateItem("dateStartOfWeek", .startOfWeek, "Đầu tuần (Start of Week)", "Start of Week"),
                    dateItem("dateEndOfWeek", .endOfWeek, "Cuối tuần (End of Week)", "End of Week"),
                ])),
                GridMenuItem(id: "transform.dayGroup", title: b("Ngày", "Day"), action: .submenu([
                    dateItem("dateDay", .day, "Ngày (Day)", "Day"),
                    dateItem("dateDayOfWeek", .dayOfWeek, "Ngày trong tuần", "Day of Week"),
                    dateItem("dateDayOfYear", .dayOfYear, "Ngày trong năm", "Day of Year"),
                    dateItem("dateStartOfDay", .startOfDay, "Đầu ngày (Start of Day)", "Start of Day"),
                    dateItem("dateEndOfDay", .endOfDay, "Cuối ngày (End of Day)", "End of Day"),
                    dateItem("dateDayName", .dayOfWeekName, "Tên thứ (Name of Day)", "Name of Day"),
                ])),
                dateItem("dateAge", .age, "Tuổi (Age)", "Age", passSource: true, sep: true),
            ]
            if context.isTimeLike(col) {
                children.append(GridMenuItem(
                    id: "transform.timeGroup",
                    title: b("Giờ", "Time"),
                    action: .submenu([
                        GridMenuItem(id: "transform.timeOnly", title: b("Chỉ lấy giờ", "Time Only"),
                                     action: .step(.extractTime(column: col, kind: .timeOnly, output: .replace, sourceType: sourceType))),
                        GridMenuItem(id: "transform.timeHour", title: b("Giờ (Hour)", "Hour"),
                                     action: .step(.extractTime(column: col, kind: .hour, output: .replace, sourceType: sourceType)), separatorBefore: true),
                        GridMenuItem(id: "transform.timeStartOfHour", title: b("Đầu giờ (Start of Hour)", "Start of Hour"),
                                     action: .step(.extractTime(column: col, kind: .startOfHour, output: .replace, sourceType: sourceType))),
                        GridMenuItem(id: "transform.timeEndOfHour", title: b("Cuối giờ (End of Hour)", "End of Hour"),
                                     action: .step(.extractTime(column: col, kind: .endOfHour, output: .replace, sourceType: sourceType))),
                        GridMenuItem(id: "transform.timeMinute", title: b("Phút (Minute)", "Minute"),
                                     action: .step(.extractTime(column: col, kind: .minute, output: .replace, sourceType: sourceType)), separatorBefore: true),
                        GridMenuItem(id: "transform.timeSecond", title: b("Giây (Second)", "Second"),
                                     action: .step(.extractTime(column: col, kind: .second, output: .replace, sourceType: sourceType))),
                    ])
                ))
            }
            return GridMenuItem(id: "transform", title: b("Chuyển đổi", "Transform"), action: .submenu(children))
        }
        if columns.count == 1, let col = columns.first, context.isTimeOnly(col) {
            let children: [GridMenuItem] = [
                GridMenuItem(id: "transform.timeHour", title: b("Giờ (Hour)", "Hour"),
                             action: .step(.extractTime(column: col, kind: .hour, output: .replace, sourceType: .time))),
                GridMenuItem(id: "transform.timeStartOfHour", title: b("Đầu giờ (Start of Hour)", "Start of Hour"),
                             action: .step(.extractTime(column: col, kind: .startOfHour, output: .replace, sourceType: .time))),
                GridMenuItem(id: "transform.timeEndOfHour", title: b("Cuối giờ (End of Hour)", "End of Hour"),
                             action: .step(.extractTime(column: col, kind: .endOfHour, output: .replace, sourceType: .time))),
                GridMenuItem(id: "transform.timeMinute", title: b("Phút (Minute)", "Minute"),
                             action: .step(.extractTime(column: col, kind: .minute, output: .replace, sourceType: .time)), separatorBefore: true),
                GridMenuItem(id: "transform.timeSecond", title: b("Giây (Second)", "Second"),
                             action: .step(.extractTime(column: col, kind: .second, output: .replace, sourceType: .time))),
            ]
            return GridMenuItem(id: "transform", title: b("Chuyển đổi", "Transform"), action: .submenu(children))
        }
        if columns.count == 1, let col = columns.first, context.isDuration(col) {
            let children: [GridMenuItem] = [
                GridMenuItem(id: "transform.durDays", title: b("Ngày (Days)", "Days"),
                             action: .step(.extractDuration(column: col, kind: .days, output: .replace))),
                GridMenuItem(id: "transform.durHours", title: b("Giờ (Hours)", "Hours"),
                             action: .step(.extractDuration(column: col, kind: .hours, output: .replace))),
                GridMenuItem(id: "transform.durMinutes", title: b("Phút (Minutes)", "Minutes"),
                             action: .step(.extractDuration(column: col, kind: .minutes, output: .replace))),
                GridMenuItem(id: "transform.durSeconds", title: b("Giây (Seconds)", "Seconds"),
                             action: .step(.extractDuration(column: col, kind: .seconds, output: .replace))),
                GridMenuItem(id: "transform.durTotalYears", title: b("Tổng số năm", "Total Years"),
                             action: .step(.extractDuration(column: col, kind: .totalYears, output: .replace)), separatorBefore: true),
                GridMenuItem(id: "transform.durTotalDays", title: b("Tổng số ngày", "Total Days"),
                             action: .step(.extractDuration(column: col, kind: .totalDays, output: .replace))),
                GridMenuItem(id: "transform.durTotalHours", title: b("Tổng số giờ", "Total Hours"),
                             action: .step(.extractDuration(column: col, kind: .totalHours, output: .replace))),
                GridMenuItem(id: "transform.durTotalMinutes", title: b("Tổng số phút", "Total Minutes"),
                             action: .step(.extractDuration(column: col, kind: .totalMinutes, output: .replace))),
                GridMenuItem(id: "transform.durTotalSeconds", title: b("Tổng số giây", "Total Seconds"),
                             action: .step(.extractDuration(column: col, kind: .totalSeconds, output: .replace))),
                GridMenuItem(id: "transform.durMultiply", title: b("Nhân…", "Multiply…"),
                             action: .popover(.durMultiply), separatorBefore: true),
                GridMenuItem(id: "transform.durDivide", title: b("Chia…", "Divide…"),
                             action: .popover(.durDivide)),
            ]
            return GridMenuItem(id: "transform", title: b("Chuyển đổi", "Transform"), action: .submenu(children))
        }
        return GridMenuItem(
            id: "transform",
            title: b("Chuyển đổi", "Transform"),
            action: .submenu([]),
            isEnabled: false,
            disabledReason: b("Chọn cột văn bản, số, ngày, giờ hoặc khoảng thời gian để chuyển đổi tại chỗ", "Select text, number, date, time, or duration columns for inline transforms")
        )
    }

    private static func buildSplitSubmenu(column: String, isText: Bool, context: QueryRibbonContext) -> GridMenuItem {
        guard isText else {
            return GridMenuItem(
                id: "splitColumn",
                title: b("Tách cột", "Split Column"),
                action: .submenu([]),
                isEnabled: false,
                disabledReason: b("Tách cột chỉ áp dụng cho cột văn bản", "Split Column only applies to text columns")
            )
        }
        let children: [GridMenuItem] = [
            GridMenuItem(id: "split.byDelimiter", title: b("Theo dấu phân cách…", "By Delimiter…"), action: .popover(.splitByDelimiter)),
            GridMenuItem(id: "split.byNumberOfChars", title: b("Theo số ký tự…", "By Number of Characters…"), action: .popover(.splitByNumberOfChars)),
            GridMenuItem(id: "split.byPositions", title: b("Theo vị trí…", "By Positions…"), action: .popover(.splitByPositions)),
            GridMenuItem(id: "split.lowercaseToUppercase", title: b("Từ chữ thường sang chữ hoa", "By Lowercase to Uppercase"),
                         action: .step(.splitByTransition(column: column, transition: .lowercaseToUppercase)), separatorBefore: true),
            GridMenuItem(id: "split.uppercaseToLowercase", title: b("Từ chữ hoa sang chữ thường", "By Uppercase to Lowercase"),
                         action: .step(.splitByTransition(column: column, transition: .uppercaseToLowercase))),
            GridMenuItem(id: "split.digitToNonDigit", title: b("Từ chữ số sang ký tự khác", "By Digit to Non-Digit"),
                         action: .step(.splitByTransition(column: column, transition: .digitToNonDigit))),
            GridMenuItem(id: "split.nonDigitToDigit", title: b("Từ ký tự khác sang chữ số", "By Non-Digit to Digit"),
                         action: .step(.splitByTransition(column: column, transition: .nonDigitToDigit))),
        ]
        return GridMenuItem(id: "splitColumn", title: b("Tách cột", "Split Column"), action: .submenu(children))
    }

    private static func buildUnpivotItems(context: QueryRibbonContext) -> [GridMenuItem] {
        let unpivotAll = QueryRibbonCommand.unpivotColumns.stepCommand(context: context)
        let unpivotOther = QueryRibbonCommand.unpivotOtherColumns.stepCommand(context: context)
        let unpivotSelected = QueryRibbonCommand.unpivotSelectedColumns.stepCommand(context: context)
        return [
            GridMenuItem(
                id: "unpivotColumns",
                title: b("Bỏ xoay cột", "Unpivot Columns"),
                action: .step(unpivotAll ?? .unpivotColumns(keep: [])),
                isEnabled: unpivotAll != nil,
                disabledReason: unpivotAll != nil ? nil : b("Chọn ít nhất một cột", "Select at least one column"),
                separatorBefore: true
            ),
            GridMenuItem(
                id: "unpivotOtherColumns",
                title: b("Bỏ xoay các cột khác", "Unpivot Other Columns"),
                action: .step(unpivotOther ?? .unpivotOtherColumns(keep: [])),
                isEnabled: unpivotOther != nil,
                disabledReason: unpivotOther != nil ? nil : b("Cần có ít nhất một cột không được chọn", "Requires at least one unselected column")
            ),
            GridMenuItem(
                id: "unpivotOnlySelectedColumns",
                title: b("Chỉ bỏ xoay cột đã chọn", "Unpivot Only Selected Columns"),
                action: .step(unpivotSelected ?? .unpivotSelectedColumns([])),
                isEnabled: unpivotSelected != nil,
                disabledReason: unpivotSelected != nil ? nil : b("Chọn ít nhất một cột", "Select at least one column")
            ),
        ]
    }

    private static func buildMoveSubmenu(context: QueryRibbonContext) -> GridMenuItem {
        let specs: [(String, QueryRibbonCommand, String, String)] = [
            ("move.left", .moveLeft, "Sang trái", "Left"),
            ("move.right", .moveRight, "Sang phải", "Right"),
            ("move.toBeginning", .moveToBeginning, "Về đầu", "To Beginning"),
            ("move.toEnd", .moveToEnd, "Về cuối", "To End"),
        ]
        let children: [GridMenuItem] = specs.map { id, cmd, vi, en in
            let step = cmd.stepCommand(context: context)
            return GridMenuItem(
                id: id,
                title: b(vi, en),
                action: .step(step ?? .reorderColumns(context.allColumns)),
                isEnabled: step != nil,
                disabledReason: step != nil ? nil : b("Cột đã ở biên theo hướng này", "Column is already at this edge")
            )
        }
        let anyEnabled = children.contains(where: \.isEnabled)
        return GridMenuItem(
            id: "move",
            title: b("Di chuyển", "Move"),
            action: .submenu(children),
            isEnabled: anyEnabled,
            disabledReason: anyEnabled ? nil : b("Không thể đổi vị trí cột", "Cannot move column"),
            separatorBefore: false
        )
    }

    // MARK: - K2-B02: Menu chuột phải ô (cùng 5 mục cho cả ô thường và ô lỗi)

    static func cellMenu(
        column: String,
        row: Int,
        value: StoredValue,
        hasError: Bool,
        daxType: DAXType,
        sourceType: MSourceType?
    ) -> [GridMenuItem] {
        let filterTitle = cellFilterMenuTitle(daxType: daxType, sourceType: sourceType)
        let filterSubmenu: GridMenuItem

        if hasError {
            filterSubmenu = GridMenuItem(
                id: "filters",
                title: filterTitle,
                action: .submenu([]),
                isEnabled: false,
                disabledReason: b("Không thể lọc theo ô lỗi", "Cannot filter by an error cell")
            )
        } else if let literal = MLiteral(value, sourceType: sourceType) {
            let ops = cellFilterOperators(daxType: daxType, sourceType: sourceType)
            let isNull = (literal == .null)
            let children = ops.map { spec in
                let supportedForNull = !isNull || spec.op == .equals || spec.op == .notEquals
                return GridMenuItem(
                    id: "filter.\(spec.id)",
                    title: spec.title,
                    action: .step(.filterRows(column: column, clauses: [FilterClause(op: spec.op, value: literal)], join: .and)),
                    isEnabled: supportedForNull,
                    disabledReason: supportedForNull ? nil : b("Toán tử này không áp dụng cho giá trị null", "This operator does not apply to null")
                )
            }
            filterSubmenu = GridMenuItem(id: "filters", title: filterTitle, action: .submenu(children))
        } else {
            filterSubmenu = GridMenuItem(
                id: "filters",
                title: filterTitle,
                action: .submenu([]),
                isEnabled: false,
                disabledReason: b("Không thể lọc theo giá trị ô này", "Cannot filter by this cell value")
            )
        }

        // [SUY ĐOÁN] Ô thường điền sẵn giá trị vào hộp Replace Values; ô lỗi để trống (chờ kiểm chứng ở CHECKLIST).
        let initialReplaceOld: String?
        if hasError {
            initialReplaceOld = nil
        } else if case .blank = value {
            initialReplaceOld = "(null)"
        } else if let special = NavigatorFormat.sourceCell(value, sourceType) {
            initialReplaceOld = special
        } else if case .string(let s) = value {
            initialReplaceOld = s
        } else {
            initialReplaceOld = NavigatorFormat.cell(value)
        }

        // V-9: ô Binary chỉ có Copy, Drill Down, Add as New Query.
        let valueItems = sourceType == .binary ? [] : [
            filterSubmenu,
            GridMenuItem(id: "replaceValues", title: b("Thay giá trị…", "Replace Values…"), action: .popover(.replaceValue, initialReplaceOld: initialReplaceOld)),
        ]
        return [GridMenuItem(id: "copy", title: b("Sao chép", "Copy"), action: .copyCell(row: row, column: column))] + valueItems + [
            GridMenuItem(id: "drillDown", title: b("Đi sâu vào ô", "Drill Down"), action: .step(.drillDown(column: column, row: row)), separatorBefore: true),
            GridMenuItem(id: "addAsNewQuery", title: b("Thêm làm truy vấn mới", "Add as New Query"), action: .addQueryFromDrillDown(column: column, row: row)),
        ]
    }

    private static func cellFilterMenuTitle(daxType: DAXType, sourceType: MSourceType?) -> Bilingual {
        switch sourceType {
        case .time: return b("Bộ lọc giờ", "Time Filters")
        case .duration: return b("Bộ lọc khoảng thời gian", "Duration Filters")
        case .dateTimeZone: return b("Bộ lọc ngày giờ kèm múi giờ", "Date/Time/Timezone Filters")
        default: break
        }
        switch daxType {
        case .string: return b("Bộ lọc văn bản", "Text Filters")
        case .integer, .double, .currency: return b("Bộ lọc số", "Number Filters")
        case .dateTime: return b("Bộ lọc ngày", "Date Filters")
        case .boolean: return b("Bộ lọc Đúng-Sai", "Boolean Filters")
        }
    }

    private struct FilterOpSpec {
        let id: String
        let op: FilterOperator
        let title: Bilingual
    }

    private static func cellFilterOperators(daxType: DAXType, sourceType: MSourceType?) -> [FilterOpSpec] {
        let effectiveType: DAXType = switch sourceType {
        case .dateTimeZone: .dateTime
        case .time, .duration: .double
        default: daxType
        }
        switch effectiveType {
        case .string:
            return [
                FilterOpSpec(id: "equals", op: .equals, title: b("Bằng", "Equals")),
                FilterOpSpec(id: "notEquals", op: .notEquals, title: b("Không bằng", "Does Not Equal")),
                FilterOpSpec(id: "beginsWith", op: .beginsWith, title: b("Bắt đầu bằng", "Begins With")),
                FilterOpSpec(id: "notBeginsWith", op: .notBeginsWith, title: b("Không bắt đầu bằng", "Does Not Begin With")),
                FilterOpSpec(id: "endsWith", op: .endsWith, title: b("Kết thúc bằng", "Ends With")),
                FilterOpSpec(id: "notEndsWith", op: .notEndsWith, title: b("Không kết thúc bằng", "Does Not End With")),
                FilterOpSpec(id: "contains", op: .contains, title: b("Chứa", "Contains")),
                FilterOpSpec(id: "notContains", op: .notContains, title: b("Không chứa", "Does Not Contain")),
            ]
        case .integer, .double, .currency:
            return [
                FilterOpSpec(id: "equals", op: .equals, title: b("Bằng", "Equals")),
                FilterOpSpec(id: "notEquals", op: .notEquals, title: b("Không bằng", "Does Not Equal")),
                FilterOpSpec(id: "greaterThan", op: .greaterThan, title: b("Lớn hơn", "Greater Than")),
                FilterOpSpec(id: "greaterThanOrEqual", op: .greaterThanOrEqual, title: b("Lớn hơn hoặc bằng", "Greater Than Or Equal To")),
                FilterOpSpec(id: "lessThan", op: .lessThan, title: b("Nhỏ hơn", "Less Than")),
                FilterOpSpec(id: "lessThanOrEqual", op: .lessThanOrEqual, title: b("Nhỏ hơn hoặc bằng", "Less Than Or Equal To")),
            ]
        case .dateTime:
            return [
                FilterOpSpec(id: "equals", op: .equals, title: b("Bằng", "Equals")),
                FilterOpSpec(id: "notEquals", op: .notEquals, title: b("Không bằng", "Does Not Equal")),
                FilterOpSpec(id: "before", op: .lessThan, title: b("Trước", "Before")),
                FilterOpSpec(id: "beforeOrEqual", op: .lessThanOrEqual, title: b("Trước hoặc bằng", "Before Or Equal To")),
                FilterOpSpec(id: "after", op: .greaterThan, title: b("Sau", "After")),
                FilterOpSpec(id: "afterOrEqual", op: .greaterThanOrEqual, title: b("Sau hoặc bằng", "After Or Equal To")),
            ]
        case .boolean:
            return [
                FilterOpSpec(id: "equals", op: .equals, title: b("Bằng", "Equals")),
                FilterOpSpec(id: "notEquals", op: .notEquals, title: b("Không bằng", "Does Not Equal")),
            ]
        }
    }

    // MARK: - K2-B03: Menu nút góc bảng (#)

    static func tableCornerMenu(context: QueryRibbonContext, hasMergeCandidates: Bool) -> [GridMenuItem] {
        let hasColumns = !context.allColumns.isEmpty
        let selectedInOrder = context.allColumns.filter { context.selectedColumns.contains($0) }
        let hasSelection = !selectedInOrder.isEmpty

        return [
            GridMenuItem(
                id: "copyTable",
                title: b("Sao chép toàn bộ bảng", "Copy Entire Table"),
                action: .copyTable,
                isEnabled: hasColumns,
                disabledReason: hasColumns ? nil : b("Bảng chưa có dữ liệu", "Table has no columns")
            ),
            GridMenuItem(id: "promoteHeaders", title: b("Dùng dòng đầu làm tiêu đề", "Use First Row as Headers"), action: .step(.promoteHeaders), separatorBefore: true),
            GridMenuItem(id: "addCustomColumn", title: b("Thêm cột tuỳ chỉnh…", "Add Custom Column…"), action: .sheet(.customColumn), separatorBefore: true),
            GridMenuItem(id: "addIndexColumn", title: b("Thêm cột chỉ mục", "Add Index Column"), action: .submenu([
                GridMenuItem(id: "index.from0", title: b("Từ 0", "From 0"), action: .step(.addIndexColumn(start: 0, step: 1))),
                GridMenuItem(id: "index.from1", title: b("Từ 1", "From 1"), action: .step(.addIndexColumn(start: 1, step: 1))),
            ])),
            GridMenuItem(
                id: "chooseColumns",
                title: b("Chọn cột…", "Choose Columns…"),
                action: .popover(.chooseColumns),
                isEnabled: hasColumns,
                disabledReason: hasColumns ? nil : b("Bảng chưa có cột", "Table has no columns"),
                separatorBefore: true
            ),
            GridMenuItem(id: "keepTopRows", title: b("Giữ N dòng đầu…", "Keep Top Rows…"), action: .popover(.keepTopRows), separatorBefore: true),
            GridMenuItem(id: "keepBottomRows", title: b("Giữ N dòng cuối…", "Keep Bottom Rows…"), action: .popover(.keepBottomRows)),
            GridMenuItem(id: "keepRowRange", title: b("Giữ một khoảng dòng…", "Keep Range of Rows…"), action: .popover(.keepRowRange)),
            GridMenuItem(
                id: "keepDuplicates",
                title: b("Giữ dòng trùng", "Keep Duplicates"),
                action: .step(.keepDuplicates(selectedInOrder)),
                isEnabled: hasSelection,
                disabledReason: hasSelection ? nil : b("Chọn ít nhất một cột", "Select at least one column")
            ),
            GridMenuItem(
                id: "keepErrors",
                title: b("Giữ dòng lỗi", "Keep Errors"),
                action: .step(.keepErrorRows(selectedInOrder)),
                isEnabled: hasColumns,
                disabledReason: hasColumns ? nil : b("Bảng chưa có cột", "Table has no columns")
            ),
            GridMenuItem(id: "removeTopRows", title: b("Xoá N dòng đầu…", "Remove Top Rows…"), action: .popover(.removeTopRows), separatorBefore: true),
            GridMenuItem(id: "removeBottomRows", title: b("Xoá N dòng cuối…", "Remove Bottom Rows…"), action: .popover(.removeBottomRows)),
            GridMenuItem(id: "removeAlternateRows", title: b("Xoá dòng xen kẽ…", "Remove Alternate Rows…"), action: .popover(.removeAlternateRows)),
            GridMenuItem(
                id: "removeDuplicates",
                title: b("Xoá dòng trùng", "Remove Duplicates"),
                action: .step(.removeDuplicates(selectedInOrder)),
                isEnabled: hasSelection,
                disabledReason: hasSelection ? nil : b("Chọn ít nhất một cột", "Select at least one column")
            ),
            GridMenuItem(
                id: "removeBlankRows",
                title: b("Xoá dòng trống", "Remove Blank Rows"),
                action: .step(.removeBlankRows),
                isEnabled: hasColumns,
                disabledReason: hasColumns ? nil : b("Bảng chưa có cột", "Table has no columns")
            ),
            GridMenuItem(
                id: "removeErrors",
                title: b("Xoá dòng lỗi", "Remove Errors"),
                action: .step(.removeErrorRows(selectedInOrder)),
                isEnabled: hasColumns,
                disabledReason: hasColumns ? nil : b("Bảng chưa có cột", "Table has no columns")
            ),
            GridMenuItem(
                id: "mergeQueries",
                title: b("Gộp truy vấn…", "Merge Queries…"),
                action: .sheet(.merge),
                isEnabled: hasMergeCandidates,
                disabledReason: hasMergeCandidates ? nil : b("Cần có truy vấn khác để gộp", "Requires another query to merge"),
                separatorBefore: true
            ),
            GridMenuItem(
                id: "appendQueries",
                title: b("Nối truy vấn…", "Append Queries…"),
                action: .sheet(.append),
                isEnabled: hasMergeCandidates,
                disabledReason: hasMergeCandidates ? nil : b("Cần có truy vấn khác để nối", "Requires another query to append")
            ),
        ]
    }
}
