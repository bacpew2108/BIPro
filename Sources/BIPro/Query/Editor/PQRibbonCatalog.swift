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
    case querySettings, formulaBar, monospaced, showWhitespace, columnQuality, columnDistribution, columnProfile
}

/// Việc trên Ribbon không phải một bước biến đổi.
enum PQAction: String, CaseIterable, Sendable {
    case closeAndApply, apply, close, merge, append, dependencies, advancedEditor, refreshPreview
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
        case .help: help
        }
    }

    static var allItems: [PQRibbonItem] { QueryRibbonTab.allCases.flatMap { groups(for: $0).flatMap(\.items) } }

    // MARK: - Lý do chưa làm

    private static let noSource = b("Thêm nguồn bằng Lấy dữ liệu ở cửa sổ chính", "Add sources with Get data in the main window")
    private static let noTransform = b("BI Pro chưa hỗ trợ phép biến đổi này", "This transform is not yet supported in BI Pro")
    private static let noDiagnostics = b("BI Pro chưa hỗ trợ chẩn đoán truy vấn", "Query diagnostics are not yet supported in BI Pro")
    private static let noWeb = b("BI Pro không mở trang web Microsoft", "BI Pro doesn't open Microsoft web pages")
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

    private static let dataTypeEntries: [PQMenuEntry] = [
        entry(.changeTypeDecimal, "Số thập phân", "Decimal Number"), entry(.changeTypeWholeNumber, "Số nguyên", "Whole Number"),
        entry(.changeTypeDateTime, "Ngày giờ", "Date/Time"), entry(.changeTypeDate, "Ngày", "Date"),
        entry(.changeTypeText, "Văn bản", "Text"), entry(.changeTypeLogical, "Đúng-Sai", "True/False"),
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

    private static func dateEntries(adding: Bool) -> [PQMenuEntry] {
        [entry(adding ? .addDateYear : .dateYear, "Năm (Year)", "Year"),
         entry(adding ? .addDateQuarter : .dateQuarter, "Quý (Quarter)", "Quarter"),
         entry(adding ? .addDateMonth : .dateMonth, "Tháng (Month)", "Month"),
         entry(adding ? .addDateMonthName : .dateMonthName, "Tên tháng (Name of Month)", "Name of Month"),
         entry(adding ? .addDateDay : .dateDay, "Ngày (Day)", "Day"),
         entry(adding ? .addDateDayName : .dateDayName, "Tên thứ (Name of Day)", "Name of Day"),
         entry(adding ? .addDateStartOfMonth : .dateStartOfMonth, "Đầu tháng (Start of Month)", "Start of Month", separator: true),
         entry(adding ? .addDateEndOfMonth : .dateEndOfMonth, "Cuối tháng (End of Month)", "End of Month")]
    }

    private static func numberGroup(_ prefix: String, _ vi: String, _ en: String) -> PQRibbonGroup {
        group("\(prefix).number", vi, en, [
            off("\(prefix).statistics", "Thống kê", "Statistics", "sum", size: .large, chevron: true, noTransform),
            off("\(prefix).standard", "Cơ bản", "Standard", "plus.forwardslash.minus", size: .large, chevron: true, noTransform),
            off("\(prefix).scientific", "Khoa học", "Scientific", "function", size: .large, chevron: true, noTransform),
            off("\(prefix).trigonometry", "Lượng giác", "Trigonometry", "triangle", chevron: true, noTransform),
            off("\(prefix).rounding", "Làm tròn", "Rounding", "circle.dashed", chevron: true, noTransform),
            off("\(prefix).information", "Thông tin", "Information", "info.circle", chevron: true, noTransform),
        ])
    }

    private static func dateTimeGroup(_ prefix: String, _ vi: String, _ en: String, adding: Bool) -> PQRibbonGroup {
        group("\(prefix).datetime", vi, en, [
            menu("\(prefix).date", "Ngày", "Date", "calendar", size: .large, dateEntries(adding: adding)),
            off("\(prefix).time", "Giờ", "Time", "clock", size: .large, chevron: true, noTransform),
            off("\(prefix).duration", "Khoảng thời gian", "Duration", "stopwatch", size: .large, chevron: true, noTransform),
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
                off("home.newSource", "Nguồn mới", "New Source", "doc.badge.plus", size: .large, chevron: true, noSource),
                off("home.recentSources", "Nguồn gần đây", "Recent Sources", "clock.arrow.circlepath", size: .large, chevron: true, noSource),
                off("home.enterData", "Nhập dữ liệu", "Enter Data", "tablecells.badge.ellipsis", size: .large, noSource),
            ]),
            group("home.dataSources", "Nguồn dữ liệu", "Data Sources", [
                off("home.dataSourceSettings", "Cài đặt nguồn dữ liệu", "Data source settings", "gearshape", size: .large,
                    b("BI Pro chưa hỗ trợ cài đặt nguồn dữ liệu", "Data source settings are not yet supported in BI Pro")),
            ]),
            group("home.parameters", "Tham số", "Parameters", [
                off("home.manageParameters", "Quản lý tham số", "Manage Parameters", "slider.horizontal.3", size: .large, chevron: true,
                    b("BI Pro chưa hỗ trợ tham số truy vấn", "Query parameters are not yet supported in BI Pro")),
            ]),
            group("home.outputData", "Dữ liệu ra", "Output Data", [
                off("home.exportResults", "Xuất kết quả truy vấn", "Export query results", "square.and.arrow.up", size: .large,
                    b("BI Pro chưa xuất kết quả truy vấn", "Exporting query results is not yet supported in BI Pro")),
            ]),
            group("home.query", "Truy vấn", "Query", [
                item("home.refreshPreview", "Làm mới xem trước", "Refresh Preview", "arrow.clockwise", size: .large, .button(.action(.refreshPreview))),
                off("home.properties", "Thuộc tính", "Properties", "list.bullet.rectangle",
                    b("Đổi tên truy vấn ở khung Query Settings", "Rename the query in the Query Settings pane")),
                item("home.advancedEditor", "Trình soạn thảo nâng cao", "Advanced Editor", "curlybraces", .button(.action(.advancedEditor))),
                off("home.manage", "Quản lý", "Manage", "tablecells", chevron: true,
                    b("BI Pro chưa hỗ trợ xoá hay nhân bản truy vấn", "Deleting or duplicating queries is not yet supported in BI Pro")),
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
                item("home.merge", "Gộp truy vấn", "Merge Queries", "arrow.triangle.merge", chevron: true, .button(.action(.merge))),
                item("home.append", "Nối truy vấn", "Append Queries", "arrow.triangle.pull", chevron: true, .button(.action(.append))),
                off("home.combineFiles", "Gộp tệp", "Combine Files", "doc.on.doc",
                    b("BI Pro chưa hỗ trợ gộp tệp", "Combining files is not yet supported in BI Pro")),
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
                off("transform.transpose", "Hoán vị", "Transpose", "arrow.triangle.swap", noTransform),
                item("transform.reverseRows", "Đảo thứ tự dòng", "Reverse Rows", "arrow.up.arrow.down", .button(.command(.reverseRows))),
                off("transform.countRows", "Đếm dòng", "Count Rows", "number.square", noTransform),
            ]),
            group("transform.anyColumn", "Cột bất kỳ", "Any Column", [
                menu("transform.dataType", "Kiểu dữ liệu", "Data Type", "number", dataTypeEntries),
                off("transform.detectType", "Tự nhận kiểu", "Detect Data Type", "wand.and.stars", noTransform),
                off("transform.rename", "Đổi tên", "Rename", "character.cursor.ibeam",
                    b("Đổi tên cột bằng cách bấm đúp tiêu đề cột", "Rename a column by double-clicking its header")),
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
                off("transform.convertToList", "Chuyển thành danh sách", "Convert to List", "list.bullet", noTransform),
            ]),
            group("transform.textColumn", "Cột văn bản", "Text Column", [
                menu("transform.splitColumn", "Tách cột", "Split Column", "rectangle.split.2x1", size: .large, splitEntries),
                menu("transform.format", "Định dạng", "Format", "textformat", size: .large, [
                    entry(.formatLowercase, "chữ thường", "lowercase"), entry(.formatUppercase, "CHỮ HOA", "UPPERCASE"),
                    entry(.formatCapitalizeEachWord, "Viết Hoa Mỗi Từ", "Capitalize Each Word"),
                    entry(.formatTrim, "Cắt khoảng trắng", "Trim"), entry(.formatClean, "Làm sạch", "Clean"),
                ]),
                off("transform.mergeColumns", "Gộp cột", "Merge Columns", "arrow.triangle.merge", noTransform),
                menu("transform.extract", "Trích xuất", "Extract", "scissors", extractEntries(adding: false)),
                off("transform.parse", "Phân tích", "Parse", "textformat.abc", chevron: true, noTransform),
            ]),
            numberGroup("transform", "Cột số", "Number Column"),
            dateTimeGroup("transform", "Cột ngày & giờ", "Date & Time Column", adding: false),
            group("transform.scripts", "Tập lệnh", "Scripts", [
                off("transform.runRScript", "Chạy mã R", "Run R script", "r.square", size: .large, noScripts),
                off("transform.runPythonScript", "Chạy mã Python", "Run Python script", "p.square", size: .large, noScripts),
            ]),
        ]
    }

    // MARK: - Add Column

    private static var addColumn: [PQRibbonGroup] {
        [
            group("add.general", "Chung", "General", [
                off("add.fromExamples", "Cột từ ví dụ", "Column From Examples", "wand.and.stars", size: .large, chevron: true, noTransform),
                item("add.customColumn", "Cột tuỳ chỉnh", "Custom Column", "plus.rectangle", size: .large, .button(.command(.addCustomColumn))),
                off("add.invokeFunction", "Gọi hàm tuỳ chỉnh", "Invoke Custom Function", "function", size: .large, noTransform),
                off("add.conditionalColumn", "Cột điều kiện", "Conditional Column", "arrow.triangle.branch", noTransform),
                menu("add.indexColumn", "Cột chỉ mục", "Index Column", "list.number", [
                    entry(.addIndexColumnFrom0, "Từ 0", "From 0"), entry(.addIndexColumnFrom1, "Từ 1", "From 1"),
                ]),
                item("add.duplicateColumn", "Nhân đôi cột", "Duplicate Column", "plus.square.on.square", .button(.command(.duplicateColumn))),
            ]),
            group("add.text", "Chung", "General", [
                off("add.format", "Định dạng", "Format", "textformat", size: .large, chevron: true, noTransform),
                off("add.mergeColumns", "Gộp cột", "Merge Columns", "arrow.triangle.merge", noTransform),
                menu("add.extract", "Trích xuất", "Extract", "scissors", extractEntries(adding: true)),
                off("add.parse", "Phân tích", "Parse", "textformat.abc", chevron: true, noTransform),
            ]),
            numberGroup("add", "Từ cột số", "From Number"),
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
                off("view.alwaysAllow", "Luôn cho phép", "Always allow", "square", size: .checkbox,
                    b("BI Pro chưa hỗ trợ tham số truy vấn", "Query parameters are not yet supported in BI Pro")),
            ]),
            group("view.columns", "Cột", "Columns", [
                off("view.goToColumn", "Đi tới cột", "Go to Column", "tablecells", size: .large,
                    b("BI Pro chưa hỗ trợ đi tới cột", "Go to Column is not yet supported in BI Pro")),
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

    // MARK: - Tools, Help

    private static var tools: [PQRibbonGroup] {
        [
            group("tools.step", "Chẩn đoán bước", "Step Diagnostics", [
                off("tools.diagnoseStep", "Chẩn đoán bước", "Diagnose Step", "waveform.path.ecg", size: .large, chevron: true, noDiagnostics),
            ]),
            group("tools.session", "Chẩn đoán phiên", "Session Diagnostics", [
                off("tools.startDiagnostics", "Bắt đầu chẩn đoán", "Start Diagnostics", "record.circle", size: .large, noDiagnostics),
                off("tools.stopDiagnostics", "Dừng chẩn đoán", "Stop Diagnostics", "stop.circle", size: .large, noDiagnostics),
            ]),
            group("tools.options", "Tuỳ chọn chẩn đoán", "Diagnostic Options", [
                off("tools.diagnosticOptions", "Tuỳ chọn chẩn đoán", "Diagnostic Options", "gearshape", size: .large, noDiagnostics),
            ]),
        ]
    }

    private static var help: [PQRibbonGroup] {
        func link(_ id: String, _ vi: String, _ en: String, _ symbol: String) -> PQRibbonItem {
            off("help.\(id)", vi, en, symbol, size: .large, noWeb)
        }
        return [
            group("help.help", "Trợ giúp", "Help", [
                link("guidedLearning", "Học có hướng dẫn", "Guided Learning", "graduationcap"),
                link("documentation", "Tài liệu", "Documentation", "book"),
                link("trainingVideos", "Video hướng dẫn", "Training Videos", "play.rectangle"),
                link("support", "Hỗ trợ", "Support", "questionmark.circle"),
                link("about", "Giới thiệu", "About", "info.circle"),
            ]),
            group("help.community", "Cộng đồng", "Community", [
                link("blog", "Blog Power BI", "Power BI Blog", "text.bubble"),
                link("community", "Cộng đồng", "Community", "person.2"),
                link("developers", "Power BI cho lập trình viên", "Power BI for developers", "chevron.left.forwardslash.chevron.right"),
                link("samples", "Mẫu", "Samples", "chart.bar.doc.horizontal"),
                link("galleries", "Thư viện cộng đồng", "Community Galleries", "photo.on.rectangle"),
                link("submitIdea", "Gửi ý tưởng", "Submit an Idea", "lightbulb"),
            ]),
        ]
    }
}
