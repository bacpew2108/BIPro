import ColumnStore
import MEngine
import Testing
@testable import BIPro

@Suite("PhaseK — K2-B01, K2-B02, K2-B03: Menu chuột phải lưới và góc bảng")
struct GridContextMenuCatalogTests {
    private func find(_ id: String, in items: [GridMenuItem]) -> GridMenuItem? {
        for item in items {
            if item.id == id { return item }
            if case .submenu(let children) = item.action, let found = find(id, in: children) {
                return found
            }
        }
        return nil
    }

    // MARK: K2-B01 Header Context Menu

    @Test("K2-B01: Menu tiêu đề một cột văn bản đủ mọi mục và ra đúng lệnh")
    func singleTextColumnHeaderMenu() throws {
        let ctx = QueryRibbonContext(
            selectedColumns: ["Label"],
            columnTypes: ["ID": .integer, "Label": .string, "Qty": .double, "Day": .dateTime],
            allColumns: ["ID", "Label", "Qty", "Day"]
        )
        let items = GridContextMenuCatalog.headerMenu(clickedColumn: "Label", context: ctx)

        #expect(find("copy", in: items)?.action == .copyColumns(["Label"]))
        #expect(find("remove", in: items)?.action == .step(.removeColumns(["Label"])))
        #expect(find("removeOtherColumns", in: items)?.action == .step(.selectColumns(["Label"])))
        #expect(find("duplicate", in: items)?.action == .step(.duplicateColumn(column: "Label", newName: "Label - Copy")))
        #expect(find("removeDuplicates", in: items)?.action == .step(.removeDuplicates(["Label"])))
        #expect(find("removeErrors", in: items)?.action == .step(.removeErrorRows(["Label"])))
        #expect(find("replaceValues", in: items)?.action == .popover(.replaceValue))
        #expect(find("replaceErrors", in: items)?.action == .popover(.replaceErrors))
        #expect(find("groupBy", in: items)?.action == .sheet(.groupBy))
        #expect(find("rename", in: items)?.action == .renameColumn("Label"))
        #expect(find("drillDown", in: items)?.action == .step(.drillDown(column: "Label", row: nil)))
        #expect(find("addAsNewQuery", in: items)?.action == .addQueryFromDrillDown(column: "Label", row: nil))

        // Change Type: đủ 12 kiểu + Using Locale
        let changeType = try #require(find("changeType", in: items))
        guard case .submenu(let typeEntries) = changeType.action else {
            Issue.record("changeType phải là submenu"); return
        }
        #expect(typeEntries.count == 13)
        #expect(find("changeType.fixedDecimal", in: typeEntries)?.action == .step(.changeType([ColumnTypeChange(column: "Label", type: .fixedDecimal)])))
        #expect(find("changeType.percentage", in: typeEntries)?.action == .step(.changeType([ColumnTypeChange(column: "Label", type: .percentage)])))
        #expect(find("changeType.time", in: typeEntries)?.action == .step(.changeType([ColumnTypeChange(column: "Label", type: .time)])))
        #expect(find("changeType.dateTimeZone", in: typeEntries)?.action == .step(.changeType([ColumnTypeChange(column: "Label", type: .dateTimeZone)])))
        #expect(find("changeType.duration", in: typeEntries)?.action == .step(.changeType([ColumnTypeChange(column: "Label", type: .duration)])))
        #expect(find("changeType.binary", in: typeEntries)?.action == .step(.changeType([ColumnTypeChange(column: "Label", type: .binary)])))
        #expect(find("changeType.usingLocale", in: typeEntries)?.action == .popover(.changeTypeUsingLocale))

        // Transform (Text)
        #expect(find("transform.lowercase", in: items)?.action == .step(.format(.lowercase, columns: ["Label"])))
        #expect(find("transform.uppercase", in: items)?.action == .step(.format(.uppercase, columns: ["Label"])))
        #expect(find("transform.trim", in: items)?.action == .step(.format(.trim, columns: ["Label"])))
        #expect(find("transform.length", in: items)?.action == .step(.extractText(column: "Label", kind: .length, newColumnName: nil)))

        // Split (enabled for single Text column)
        let split = try #require(find("splitColumn", in: items))
        #expect(split.isEnabled)
        #expect(find("split.byDelimiter", in: items)?.action == .popover(.splitByDelimiter))
        #expect(find("split.digitToNonDigit", in: items)?.action == .step(.splitByTransition(column: "Label", transition: .digitToNonDigit)))

        // Fill
        #expect(find("fill.down", in: items)?.action == .step(.fillDown(["Label"])))
        #expect(find("fill.up", in: items)?.action == .step(.fillUp(["Label"])))

        // Unpivot (3)
        #expect(find("unpivotColumns", in: items)?.action == .step(.unpivotColumns(keep: ["ID", "Qty", "Day"])))
        #expect(find("unpivotOtherColumns", in: items)?.action == .step(.unpivotOtherColumns(keep: ["Label"])))
        #expect(find("unpivotOnlySelectedColumns", in: items)?.action == .step(.unpivotSelectedColumns(["Label"])))

        // Move
        #expect(find("move.left", in: items)?.action == .step(.reorderColumns(["Label", "ID", "Qty", "Day"])))
        #expect(find("move.right", in: items)?.action == .step(.reorderColumns(["ID", "Qty", "Label", "Day"])))
        #expect(find("move.toBeginning", in: items)?.action == .step(.reorderColumns(["Label", "ID", "Qty", "Day"])))
        #expect(find("move.toEnd", in: items)?.action == .step(.reorderColumns(["ID", "Qty", "Day", "Label"])))
    }

    @Test("K2-B01: Menu tiêu đề nhiều cột bỏ mục chỉ dành cho một cột và gộp lệnh cho mọi cột chọn")
    func multiColumnHeaderMenu() {
        let ctx = QueryRibbonContext(
            selectedColumns: ["Label", "Input"],
            columnTypes: ["ID": .integer, "Label": .string, "Qty": .double, "Input": .string],
            allColumns: ["ID", "Label", "Qty", "Input"]
        )
        let items = GridContextMenuCatalog.headerMenu(clickedColumn: "Label", context: ctx)

        #expect(find("copy", in: items)?.action == .copyColumns(["Label", "Input"]))
        #expect(find("remove", in: items)?.action == .step(.removeColumns(["Label", "Input"])))
        #expect(find("removeOtherColumns", in: items)?.action == .step(.selectColumns(["Label", "Input"])))
        #expect(find("removeDuplicates", in: items)?.action == .step(.removeDuplicates(["Label", "Input"])))
        #expect(find("removeErrors", in: items)?.action == .step(.removeErrorRows(["Label", "Input"])))
        #expect(find("fill.down", in: items)?.action == .step(.fillDown(["Label", "Input"])))
        #expect(find("changeType.text", in: items)?.action == .step(.changeType([
            ColumnTypeChange(column: "Label", type: .text),
            ColumnTypeChange(column: "Input", type: .text),
        ])))

        // Mục chỉ dành cho một cột không xuất hiện ở menu nhiều cột (khớp quan sát W0)
        #expect(find("duplicate", in: items) == nil)
        #expect(find("splitColumn", in: items) == nil)
        #expect(find("rename", in: items) == nil)
        #expect(find("drillDown", in: items) == nil)
        #expect(find("addAsNewQuery", in: items) == nil)
    }

    @Test("K2-B01: Cột không phải Text vô hiệu Split kèm lý do")
    func nonTextColumnDisablesSplit() throws {
        let ctx = QueryRibbonContext(
            selectedColumns: ["Day"],
            columnTypes: ["Day": .dateTime],
            allColumns: ["Day"]
        )
        let items = GridContextMenuCatalog.headerMenu(clickedColumn: "Day", context: ctx)
        let split = try #require(find("splitColumn", in: items))
        #expect(!split.isEnabled)
        #expect(split.disabledReason != nil)

        // Transform cho cột Date có các phép trích ngày
        #expect(find("transform.dateYear", in: items)?.action == .step(.extractDate(column: "Day", kind: .year, newColumnName: nil)))
    }

    // MARK: K2-B02 Cell Context Menu

    @Test("K2-B02: Menu ô Text, Number, Date sinh đúng lệnh filterRows, Replace, Drill Down, Add as New Query")
    func cellMenuForTextNumberDate() throws {
        let textItems = GridContextMenuCatalog.cellMenu(
            column: "Label", row: 0, value: .string("Alpha"), hasError: false, daxType: .string, sourceType: nil
        )
        #expect(textItems.count == 5)
        #expect(find("copy", in: textItems)?.action == .copyCell(row: 0, column: "Label"))
        #expect(find("filter.notEquals", in: textItems)?.action == .step(
            .filterRows(column: "Label", clauses: [FilterClause(op: .notEquals, value: .text("Alpha"))], join: .and)
        ))
        #expect(find("filter.contains", in: textItems)?.action == .step(
            .filterRows(column: "Label", clauses: [FilterClause(op: .contains, value: .text("Alpha"))], join: .and)
        ))
        #expect(find("replaceValues", in: textItems)?.action == .popover(.replaceValue, initialReplaceOld: "Alpha"))
        #expect(find("drillDown", in: textItems)?.action == .step(.drillDown(column: "Label", row: 0)))
        #expect(find("addAsNewQuery", in: textItems)?.action == .addQueryFromDrillDown(column: "Label", row: 0))

        let numItems = GridContextMenuCatalog.cellMenu(
            column: "Qty", row: 2, value: .double(1.5), hasError: false, daxType: .double, sourceType: nil
        )
        #expect(numItems.count == 5)
        #expect(find("filter.greaterThanOrEqual", in: numItems)?.action == .step(
            .filterRows(column: "Qty", clauses: [FilterClause(op: .greaterThanOrEqual, value: .number(1.5))], join: .and)
        ))

        let dateSerial = 45_658.0 // 2025-01-01
        let dateItems = GridContextMenuCatalog.cellMenu(
            column: "Day", row: 1, value: .dateTime(dateSerial), hasError: false, daxType: .dateTime, sourceType: .date
        )
        #expect(dateItems.count == 5)
        #expect(find("filter.after", in: dateItems)?.action == .step(
            .filterRows(column: "Day", clauses: [FilterClause(op: .greaterThan, value: .date(dateSerial))], join: .and)
        ))
        #expect(find("drillDown", in: dateItems)?.action == .step(.drillDown(column: "Day", row: 1)))
    }

    @Test("K2-B02: Ô lỗi dùng đúng 5 mục như Desktop; không chứa Remove/Replace Errors")
    func errorCellUsesSameFiveItems() throws {
        let errorItems = GridContextMenuCatalog.cellMenu(
            column: "Label", row: 6, value: .blank, hasError: true, daxType: .string, sourceType: nil
        )
        #expect(errorItems.map(\.id) == ["copy", "filters", "replaceValues", "drillDown", "addAsNewQuery"])
        #expect(find("removeErrors", in: errorItems) == nil)
        #expect(find("replaceErrors", in: errorItems) == nil)
        let filters = try #require(find("filters", in: errorItems))
        #expect(!filters.isEnabled)
        #expect(filters.disabledReason != nil)
        #expect(find("replaceValues", in: errorItems)?.action == .popover(.replaceValue, initialReplaceOld: nil))
        #expect(find("drillDown", in: errorItems)?.action == .step(.drillDown(column: "Label", row: 6)))
        #expect(find("addAsNewQuery", in: errorItems)?.action == .addQueryFromDrillDown(column: "Label", row: 6))
    }

    // MARK: K2-B03 Table Corner Menu

    @Test("K2-B03: Nút góc bảng đủ Promote Headers, Custom Column, Index, Choose Columns, Keep/Remove Rows, Merge, Append, Copy bảng")
    func tableCornerMenuItemsAndMergeAvailability() throws {
        let ctx = QueryRibbonContext(
            selectedColumns: ["ID"],
            columnTypes: ["ID": .integer, "Label": .string],
            allColumns: ["ID", "Label"]
        )
        let withMerge = GridContextMenuCatalog.tableCornerMenu(context: ctx, hasMergeCandidates: true)
        #expect(find("copyTable", in: withMerge)?.action == .copyTable)
        #expect(find("promoteHeaders", in: withMerge)?.action == .step(.promoteHeaders))
        #expect(find("addCustomColumn", in: withMerge)?.action == .sheet(.customColumn))
        #expect(find("index.from0", in: withMerge)?.action == .step(.addIndexColumn(start: 0, step: 1)))
        #expect(find("index.from1", in: withMerge)?.action == .step(.addIndexColumn(start: 1, step: 1)))
        #expect(find("chooseColumns", in: withMerge)?.action == .popover(.chooseColumns))
        #expect(find("keepTopRows", in: withMerge)?.action == .popover(.keepTopRows))
        #expect(find("keepBottomRows", in: withMerge)?.action == .popover(.keepBottomRows))
        #expect(find("keepRowRange", in: withMerge)?.action == .popover(.keepRowRange))
        #expect(find("keepDuplicates", in: withMerge)?.action == .step(.keepDuplicates(["ID"])))
        #expect(find("keepErrors", in: withMerge)?.action == .step(.keepErrorRows(["ID"])))
        #expect(find("removeTopRows", in: withMerge)?.action == .popover(.removeTopRows))
        #expect(find("removeBottomRows", in: withMerge)?.action == .popover(.removeBottomRows))
        #expect(find("removeAlternateRows", in: withMerge)?.action == .popover(.removeAlternateRows))
        #expect(find("removeDuplicates", in: withMerge)?.action == .step(.removeDuplicates(["ID"])))
        #expect(find("removeBlankRows", in: withMerge)?.action == .step(.removeBlankRows))
        #expect(find("removeErrors", in: withMerge)?.action == .step(.removeErrorRows(["ID"])))
        #expect(find("mergeQueries", in: withMerge)?.isEnabled == true)
        #expect(find("appendQueries", in: withMerge)?.isEnabled == true)

        let noMerge = GridContextMenuCatalog.tableCornerMenu(context: ctx, hasMergeCandidates: false)
        let mergeItem = try #require(find("mergeQueries", in: noMerge))
        let appendItem = try #require(find("appendQueries", in: noMerge))
        #expect(!mergeItem.isEnabled && mergeItem.disabledReason != nil)
        #expect(!appendItem.isEnabled && appendItem.disabledReason != nil)
    }

    // MARK: B-F4 & B-F8

    @Test("B-F4: Menu ô Time, Duration, DateTimeZone dùng MLiteral(value, sourceType:) sinh đúng literal lọc")
    func cellMenuUsesTypedLiteralsForTimeDurationAndDateTimeZone() throws {
        // Time
        let timeSerial = 13.0 / 24.0
        let timeItems = GridContextMenuCatalog.cellMenu(
            column: "T", row: 0, value: .dateTime(timeSerial), hasError: false, daxType: .dateTime, sourceType: .time
        )
        let timeEq = try #require(find("filter.equals", in: timeItems))
        guard case .step(.filterRows(_, let timeClauses, _)) = timeEq.action,
              case .time = timeClauses.first?.value else {
            Issue.record("Menu ô Time phải sinh MLiteral.time, nhận \(timeEq.action)"); return
        }
        #expect(find("replaceValues", in: timeItems)?.action == .popover(.replaceValue, initialReplaceOld: "13:00:00"))

        // Duration
        let durDays = 1.0 + (2.0 * 3600.0 + 3.0 * 60.0 + 4.0) / 86_400.0
        let durItems = GridContextMenuCatalog.cellMenu(
            column: "D", row: 0, value: .double(durDays), hasError: false, daxType: .double, sourceType: .duration
        )
        let durEq = try #require(find("filter.equals", in: durItems))
        guard case .step(.filterRows(_, let durClauses, _)) = durEq.action,
              case .duration = durClauses.first?.value else {
            Issue.record("Menu ô Duration phải sinh MLiteral.duration, nhận \(durEq.action)"); return
        }
        #expect(find("replaceValues", in: durItems)?.action == .popover(.replaceValue, initialReplaceOld: "1.02:03:04"))

        // DateTimeZone
        let zoneItems = GridContextMenuCatalog.cellMenu(
            column: "Z", row: 0, value: .string("2025-01-02T13:04:05+07:00"), hasError: false, daxType: .string, sourceType: .dateTimeZone
        )
        let zoneEq = try #require(find("filter.equals", in: zoneItems))
        guard case .step(.filterRows(_, let zoneClauses, _)) = zoneEq.action,
              case .dateTimeZone(_, let offset) = zoneClauses.first?.value else {
            Issue.record("Menu ô DateTimeZone phải sinh MLiteral.dateTimeZone, nhận \(zoneEq.action)"); return
        }
        #expect(offset == 420)
        // DateTimeZone dùng toán tử so sánh ngày (after/before), không dùng contains
        #expect(find("filter.after", in: zoneItems) != nil)
        #expect(find("filter.contains", in: zoneItems) == nil)
    }

    @Test("B-F8: Replace Values từ menu ô Date dựng ngữ cảnh đủ dateColumns và sinh #date thay đúng dòng")
    @MainActor
    func replaceValuesFromDateCellPopoverEmitsDateLiteral() async throws {
        let state = QueryEditorState()
        state.addQuery(QueryModel(name: "Q", steps: [
            QueryStep(name: "Source", expression: #"#table(type table [Day = date], {{#date(2025, 1, 1)}, {#date(2025, 1, 2)}})"#),
        ]), base: nil)
        await state.refresh()
        let table = try #require(state.preview)
        let dayCol = try #require(table.columns.first)
        #expect(dayCol.sourceType == .date)

        let cellItems = GridContextMenuCatalog.cellMenu(
            column: "Day", row: 0, value: table.value(row: 0, column: 0),
            hasError: false, daxType: dayCol.data.type, sourceType: dayCol.sourceType
        )
        guard case .popover(.replaceValue, let initialOld) = find("replaceValues", in: cellItems)?.action else {
            Issue.record("Mong đợi popover replaceValue từ menu ô Date"); return
        }
        #expect(initialOld == "2025-01-01")

        var ctx = QueryCommandPopoverView.makeContext(
            selectedColumns: ["Day"],
            columnTypes: ["Day": dayCol.data.type],
            columnSourceTypes: ["Day": .date],
            allColumns: ["Day"]
        )
        ctx.replaceOld = initialOld
        ctx.replaceNew = "2025-02-01"
        let cmd = try #require(QueryRibbonCommand.replaceValue.stepCommand(context: ctx))
        #expect(state.perform(cmd) == .applied)
        await state.refresh()

        let expression = try #require(state.selectedQuery?.steps.last?.expression)
        #expect(expression.contains("#date(2025, 1, 1)"), "M: \(expression)")
        #expect(expression.contains("#date(2025, 2, 1)"), "M: \(expression)")
        #expect(!expression.contains("#datetime("), "M không được sinh #datetime: \(expression)")

        // Dòng 0 thực sự đổi thành 2025-02-01 (serial 45689)
        let replaced = try #require(state.preview)
        #expect(NavigatorFormat.cell(replaced.value(row: 0, column: 0)) == "2025-02-01")
        #expect(NavigatorFormat.cell(replaced.value(row: 1, column: 0)) == "2025-01-02")
    }
}
