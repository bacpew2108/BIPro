import Testing
import ColumnStore
import MEngine
@testable import BIPro

@Suite struct QueryRibbonCommandTests {
    @Test func testRemoveColumns() {
        let cmd = QueryRibbonCommand.removeColumns
        #expect(cmd.tab == .home)
        #expect(cmd.isAvailable)

        // Missing input
        let emptyCtx = QueryRibbonContext(selectedColumns: [])
        #expect(cmd.stepCommand(context: emptyCtx) == nil)
        #expect(!cmd.isEnabled(context: emptyCtx))

        // Valid input
        let validCtx = QueryRibbonContext(selectedColumns: ["Region", "Qty"])
        #expect(cmd.stepCommand(context: validCtx) == .removeColumns(["Region", "Qty"]))
        #expect(cmd.isEnabled(context: validCtx))
    }

    @Test func testSortRows() {
        let asc = QueryRibbonCommand.sortAscending
        let desc = QueryRibbonCommand.sortDescending
        #expect(asc.tab == .home && desc.tab == .home)

        // Missing input
        let emptyCtx = QueryRibbonContext(selectedColumns: [])
        #expect(asc.stepCommand(context: emptyCtx) == nil)
        #expect(desc.stepCommand(context: emptyCtx) == nil)
        #expect(!asc.isEnabled(context: emptyCtx))
        #expect(!desc.isEnabled(context: emptyCtx))

        // Valid input
        let validCtx = QueryRibbonContext(selectedColumns: ["Region", "Qty"])
        #expect(asc.stepCommand(context: validCtx) == .sortRows([
            SortKey(column: "Region", descending: false),
            SortKey(column: "Qty", descending: false)
        ]))
        #expect(desc.stepCommand(context: validCtx) == .sortRows([
            SortKey(column: "Region", descending: true),
            SortKey(column: "Qty", descending: true)
        ]))
        #expect(asc.isEnabled(context: validCtx))
        #expect(desc.isEnabled(context: validCtx))
    }

    @Test func testKeepAndRemoveTopRows() {
        let keep = QueryRibbonCommand.keepTopRows
        let remove = QueryRibbonCommand.removeTopRows

        // Missing input
        let emptyCtx = QueryRibbonContext(rowCount: nil)
        #expect(keep.stepCommand(context: emptyCtx) == nil)
        #expect(remove.stepCommand(context: emptyCtx) == nil)

        let zeroCtx = QueryRibbonContext(rowCount: 0)
        #expect(keep.stepCommand(context: zeroCtx) == nil)
        #expect(remove.stepCommand(context: zeroCtx) == nil)

        // Valid input
        let validCtx = QueryRibbonContext(rowCount: 100)
        #expect(keep.stepCommand(context: validCtx) == .keepTopRows(100))
        #expect(remove.stepCommand(context: validCtx) == .removeTopRows(100))
    }

    @Test func testRemoveDuplicates() {
        let cmd = QueryRibbonCommand.removeDuplicates

        // Missing input
        let emptyCtx = QueryRibbonContext(selectedColumns: [])
        #expect(cmd.stepCommand(context: emptyCtx) == nil)
        #expect(!cmd.isEnabled(context: emptyCtx))

        // Valid input
        let validCtx = QueryRibbonContext(selectedColumns: ["Region"])
        #expect(cmd.stepCommand(context: validCtx) == .removeDuplicates(["Region"]))
        #expect(cmd.isEnabled(context: validCtx))
    }

    @Test func rowCommandsUseOneBasedPositionsAndSelectedColumns() {
        var context = QueryRibbonContext(selectedColumns: ["Qty"], allColumns: ["ID", "Qty"], rowCount: 3)
        #expect(QueryRibbonCommand.keepBottomRows.stepCommand(context: context) == .keepBottomRows(3))
        #expect(QueryRibbonCommand.removeBottomRows.stepCommand(context: context) == .removeBottomRows(3))
        #expect(QueryRibbonCommand.keepRowRange.stepCommand(context: context) == nil)
        context.firstRow = 2
        context.alternateKeepRows = 1
        #expect(QueryRibbonCommand.keepRowRange.stepCommand(context: context) == .keepRowRange(offset: 1, count: 3))
        #expect(QueryRibbonCommand.removeAlternateRows.stepCommand(context: context) == .removeAlternateRows(offset: 1, remove: 3, keep: 1))
        context.firstRow = 0
        #expect(QueryRibbonCommand.keepRowRange.stepCommand(context: context) == nil)
        #expect(QueryRibbonCommand.removeAlternateRows.stepCommand(context: context) == nil)
        #expect(QueryRibbonCommand.keepDuplicates.stepCommand(context: context) == .keepDuplicates(["Qty"]))
        #expect(QueryRibbonCommand.keepErrorRows.stepCommand(context: context) == .keepErrorRows(["Qty"]))
        #expect(QueryRibbonCommand.removeErrorRows.stepCommand(context: context) == .removeErrorRows(["Qty"]))
        #expect(QueryRibbonCommand.removeBlankRows.stepCommand(context: context) == .removeBlankRows)
        context.selectedColumns = []
        #expect(QueryRibbonCommand.removeErrorRows.stepCommand(context: context) == .removeErrorRows([]))
        #expect(QueryRibbonCommand.keepDuplicates.stepCommand(context: context) == nil)
    }

    @Test func testPromoteHeaders() {
        let cmd = QueryRibbonCommand.promoteHeaders
        let ctx = QueryRibbonContext()
        #expect(cmd.stepCommand(context: ctx) == .promoteHeaders)
        #expect(cmd.isEnabled(context: ctx))
    }

    @Test func testChangeTypes() {
        let validCtx = QueryRibbonContext(selectedColumns: ["Qty"])
        let emptyCtx = QueryRibbonContext(selectedColumns: [])

        #expect(QueryRibbonCommand.changeTypeWholeNumber.stepCommand(context: validCtx) ==
            .changeType([ColumnTypeChange(column: "Qty", type: .wholeNumber)]))
        #expect(QueryRibbonCommand.changeTypeWholeNumber.stepCommand(context: emptyCtx) == nil)

        #expect(QueryRibbonCommand.changeTypeDecimal.stepCommand(context: validCtx) ==
            .changeType([ColumnTypeChange(column: "Qty", type: .decimal)]))
        #expect(QueryRibbonCommand.changeTypeDecimal.stepCommand(context: emptyCtx) == nil)

        #expect(QueryRibbonCommand.changeTypeText.stepCommand(context: validCtx) ==
            .changeType([ColumnTypeChange(column: "Qty", type: .text)]))
        #expect(QueryRibbonCommand.changeTypeText.stepCommand(context: emptyCtx) == nil)

        #expect(QueryRibbonCommand.changeTypeDate.stepCommand(context: validCtx) ==
            .changeType([ColumnTypeChange(column: "Qty", type: .date)]))
        #expect(QueryRibbonCommand.changeTypeDate.stepCommand(context: emptyCtx) == nil)

        #expect(QueryRibbonCommand.changeTypeDateTime.stepCommand(context: validCtx) ==
            .changeType([ColumnTypeChange(column: "Qty", type: .dateTime)]))
        #expect(QueryRibbonCommand.changeTypeDateTime.stepCommand(context: emptyCtx) == nil)

        #expect(QueryRibbonCommand.changeTypeLogical.stepCommand(context: validCtx) ==
            .changeType([ColumnTypeChange(column: "Qty", type: .logical)]))
        #expect(QueryRibbonCommand.changeTypeLogical.stepCommand(context: emptyCtx) == nil)
    }

    @Test func testReplaceValue() {
        let cmd = QueryRibbonCommand.replaceValue

        // Missing column
        let noColCtx = QueryRibbonContext(selectedColumns: [], replaceOld: "North", replaceNew: "Bac")
        #expect(cmd.stepCommand(context: noColCtx) == nil)
        #expect(!cmd.isEnabled(context: noColCtx))

        // Missing old/new
        let missingParamCtx = QueryRibbonContext(selectedColumns: ["Region"], replaceOld: nil, replaceNew: "Bac")
        #expect(cmd.stepCommand(context: missingParamCtx) == nil)

        // Valid
        let validCtx = QueryRibbonContext(selectedColumns: ["Region"], replaceOld: "North", replaceNew: "Bac")
        #expect(cmd.stepCommand(context: validCtx) == .replaceValue(old: .text("North"), new: .text("Bac"), columns: ["Region"]))
        #expect(cmd.isEnabled(context: validCtx))
    }

    @Test func testFilterEquals() {
        let cmd = QueryRibbonCommand.filterEquals

        // Missing column
        let noColCtx = QueryRibbonContext(selectedColumns: [], filterValues: [.number(1)])
        #expect(cmd.stepCommand(context: noColCtx) == nil)
        #expect(!cmd.isEnabled(context: noColCtx))

        // Multiple columns selected (only exactly 1 is allowed)
        let multiColCtx = QueryRibbonContext(selectedColumns: ["A", "B"], filterValues: [.number(1)])
        #expect(cmd.stepCommand(context: multiColCtx) == nil)
        #expect(!cmd.isEnabled(context: multiColCtx))

        // Missing values
        let noValCtx = QueryRibbonContext(selectedColumns: ["Qty"], filterValues: nil)
        #expect(cmd.stepCommand(context: noValCtx) == nil)

        // Valid
        let validCtx = QueryRibbonContext(selectedColumns: ["Qty"], filterValues: [.number(1), .number(2)])
        #expect(cmd.stepCommand(context: validCtx) == .filterEquals(column: "Qty", values: [.number(1), .number(2)]))
        #expect(cmd.isEnabled(context: validCtx))
    }

    @Test func replacementsRespectColumnTypes() {
        let number = QueryRibbonContext(selectedColumns: ["Qty"], columnTypes: ["Qty": .integer],
                                        replaceOld: "10", replaceNew: "0")
        #expect(QueryRibbonCommand.replaceValue.stepCommand(context: number) ==
                .replaceValue(old: .number(10), new: .number(0), columns: ["Qty"]))

        let text = QueryRibbonContext(selectedColumns: ["Product"], columnTypes: ["Product": .string],
                                      replaceOld: "true", replaceNew: "")
        #expect(QueryRibbonCommand.replaceValue.stepCommand(context: text) ==
                .replaceValue(old: .text("true"), new: .text(""), columns: ["Product"]))

        let error = QueryRibbonContext(selectedColumns: ["Active"], columnTypes: ["Active": .boolean],
                                       replaceErrorText: "false")
        #expect(QueryRibbonCommand.replaceErrors.stepCommand(context: error) ==
                .replaceErrors([ErrorReplacement(column: "Active", value: .logical(false))]))
        #expect(QueryRibbonCommand.replacementLiteral("ten", type: .integer) == nil)
        #expect(QueryRibbonCommand.replacementLiteral("(null)", type: .string) == .null)
    }

    @Test func replaceDateUsesDateLiteralsAndKeepsDatetimeSeparate() throws {
        var context = QueryRibbonContext(selectedColumns: ["Day"], columnTypes: ["Day": .dateTime, "Stamp": .dateTime],
                                         replaceOld: "2025-01-01", replaceNew: "2025-02-01", replaceErrorText: "2025-02-01")
        context.dateColumns = ["Day"]
        let replacement = try #require(QueryRibbonCommand.replaceValue.stepCommand(context: context))
        let step = try #require(StepFactory.steps(for: replacement, after: "Source", existingNames: ["Source"]).first)
        #expect(step.expression == #"Table.ReplaceValue(Source,#date(2025, 1, 1),#date(2025, 2, 1),Replacer.ReplaceValue,{"Day"})"#)

        let errorReplacement = try #require(QueryRibbonCommand.replaceErrors.stepCommand(context: context))
        let errorStep = try #require(StepFactory.steps(for: errorReplacement, after: "Source", existingNames: ["Source"]).first)
        #expect(errorStep.expression.contains("#date(2025, 2, 1)"))

        context.selectedColumns = ["Stamp"]
        let stamp = try #require(QueryRibbonCommand.replaceValue.stepCommand(context: context))
        let stampStep = try #require(StepFactory.steps(for: stamp, after: "Source", existingNames: ["Source"]).first)
        #expect(stampStep.expression.contains("#datetime(2025, 1, 1, 0, 0, 0)"))
        // V-8: hai cột khác kiểu dùng hộp kiểu Any như Desktop: chữ, thay cả giá trị.
        context.selectedColumns = ["Day", "Stamp"]
        #expect(QueryRibbonCommand.replaceValue.stepCommand(context: context)
            == .replaceValue(old: .text("2025-01-01"), new: .text("2025-02-01"), columns: ["Day", "Stamp"], wholeValue: true))
    }

    @Test func selectMoveAndDuplicateColumns() {
        let columns = QueryRibbonContext(selectedColumns: ["B", "C"], allColumns: ["A", "B", "C", "D"])
        #expect(QueryRibbonCommand.chooseColumns.stepCommand(context: columns) == .selectColumns(["B", "C"]))
        #expect(QueryRibbonCommand.moveLeft.stepCommand(context: columns) == .reorderColumns(["B", "C", "A", "D"]))
        #expect(QueryRibbonCommand.moveRight.stepCommand(context: columns) == .reorderColumns(["A", "D", "B", "C"]))
        #expect(QueryRibbonCommand.duplicateColumn.stepCommand(context: columns) == nil)
        let copy = QueryRibbonContext(selectedColumns: ["B"], allColumns: ["A", "B", "C"])
        #expect(QueryRibbonCommand.duplicateColumn.stepCommand(context: copy) == .duplicateColumn(column: "B", newName: "B - Copy"))
    }

    @Test func testReverseRows() {
        let cmd = QueryRibbonCommand.reverseRows
        #expect(cmd.tab == .transform)
        let ctx = QueryRibbonContext()
        #expect(cmd.stepCommand(context: ctx) == .reverseRows)
        #expect(cmd.isEnabled(context: ctx))
    }

    @Test func testFill() {
        let down = QueryRibbonCommand.fillDown
        let up = QueryRibbonCommand.fillUp
        #expect(down.tab == .transform && up.tab == .transform)

        // Missing column
        let emptyCtx = QueryRibbonContext(selectedColumns: [])
        #expect(down.stepCommand(context: emptyCtx) == nil)
        #expect(up.stepCommand(context: emptyCtx) == nil)
        #expect(!down.isEnabled(context: emptyCtx))
        #expect(!up.isEnabled(context: emptyCtx))

        // Valid
        let validCtx = QueryRibbonContext(selectedColumns: ["Region"])
        #expect(down.stepCommand(context: validCtx) == .fillDown(["Region"]))
        #expect(up.stepCommand(context: validCtx) == .fillUp(["Region"]))
        #expect(down.isEnabled(context: validCtx))
        #expect(up.isEnabled(context: validCtx))
    }

    @Test func testTextFormats() {
        let lower = QueryRibbonCommand.formatLowercase
        let upper = QueryRibbonCommand.formatUppercase
        let cap = QueryRibbonCommand.formatCapitalizeEachWord
        let trim = QueryRibbonCommand.formatTrim
        let clean = QueryRibbonCommand.formatClean

        // Non-string column -> nil
        let intCtx = QueryRibbonContext(selectedColumns: ["Qty"], columnTypes: ["Qty": .integer])
        #expect(lower.stepCommand(context: intCtx) == nil)
        #expect(upper.stepCommand(context: intCtx) == nil)
        #expect(!lower.isEnabled(context: intCtx))

        // Empty selected columns -> nil
        let emptyCtx = QueryRibbonContext(selectedColumns: [])
        #expect(lower.stepCommand(context: emptyCtx) == nil)

        // Valid string column
        let strCtx = QueryRibbonContext(selectedColumns: ["Product"], columnTypes: ["Product": .string])
        #expect(lower.stepCommand(context: strCtx) == .format(.lowercase, columns: ["Product"]))
        #expect(upper.stepCommand(context: strCtx) == .format(.uppercase, columns: ["Product"]))
        #expect(cap.stepCommand(context: strCtx) == .format(.capitalizeEachWord, columns: ["Product"]))
        #expect(trim.stepCommand(context: strCtx) == .format(.trim, columns: ["Product"]))
        #expect(clean.stepCommand(context: strCtx) == .format(.clean, columns: ["Product"]))
        #expect(lower.isEnabled(context: strCtx))
    }

    @Test func testSplitByDelimiter() {
        let cmd = QueryRibbonCommand.splitByDelimiter
        #expect(cmd.tab == .transform)

        // Valid string column with space delimiter and 2 columns
        let validCtx = QueryRibbonContext(
            selectedColumns: ["Vung"],
            columnTypes: ["Vung": .string],
            delimiter: " ",
            splitColumnCount: 2
        )
        #expect(cmd.stepCommand(context: validCtx) == .splitByDelimiter(column: "Vung", delimiter: " ", into: ["Vung.1", "Vung.2"]))
        #expect(cmd.isEnabled(context: validCtx))

        // On integer column -> nil
        let intCtx = QueryRibbonContext(
            selectedColumns: ["Qty"],
            columnTypes: ["Qty": .integer],
            delimiter: " ",
            splitColumnCount: 2
        )
        #expect(cmd.stepCommand(context: intCtx) == nil)
        #expect(!cmd.isEnabled(context: intCtx))

        // Empty delimiter -> nil
        let emptyDelimCtx = QueryRibbonContext(
            selectedColumns: ["Vung"],
            columnTypes: ["Vung": .string],
            delimiter: "",
            splitColumnCount: 2
        )
        #expect(cmd.stepCommand(context: emptyDelimCtx) == nil)

        // Column count < 2 -> nil
        let invalidCountCtx = QueryRibbonContext(
            selectedColumns: ["Vung"],
            columnTypes: ["Vung": .string],
            delimiter: " ",
            splitColumnCount: 1
        )
        #expect(cmd.stepCommand(context: invalidCountCtx) == nil)
    }

    @Test func splitByPositionsValidatesInputAndKeepsExistingColumns() {
        var context = QueryRibbonContext(
            selectedColumns: ["Code"], columnTypes: ["Code": .string], allColumns: ["Code", "Code.1"]
        )
        let positions = QueryRibbonCommand.splitByPositions
        let transition = QueryRibbonCommand.splitDigitToNonDigit
        #expect(positions.isEnabled(context: context))
        for input in [[-1, 2], [0, 3, 3], [0, 5, 2], [0]] {
            context.splitPositions = input
            #expect(positions.stepCommand(context: context) == nil)
        }

        context.splitPositions = [0, 2, 4]
        #expect(positions.stepCommand(context: context) ==
                .splitByPositions(column: "Code", positions: [0, 2, 4], into: ["Code.2", "Code.3", "Code.4"]))
        #expect(transition.stepCommand(context: context) == .splitByTransition(column: "Code", transition: .digitToNonDigit))

        context.columnTypes["Code"] = .integer
        #expect(!positions.isEnabled(context: context))
        #expect(!transition.isEnabled(context: context))
    }

    @Test func testUnavailableCommands() {
        let groupBy = QueryRibbonCommand.groupByCount
        let unpivot = QueryRibbonCommand.unpivotOtherColumns
        let pivot = QueryRibbonCommand.pivot

        #expect(groupBy.isAvailable)
        #expect(unpivot.isAvailable)
        #expect(pivot.isAvailable)

        let ctx = QueryRibbonContext(selectedColumns: ["Product", "Value"], allColumns: ["Product", "Value", "ID"])
        #expect(groupBy.isEnabled(context: ctx))
        #expect(unpivot.isEnabled(context: ctx))
        #expect(!pivot.isEnabled(context: ctx))
    }

    @Test func unpivotCommandsPreserveTheCorrectColumnsAndAvoidNameCollisions() {
        let context = QueryRibbonContext(selectedColumns: ["Feb", "Jan"], allColumns: ["Attribute", "Jan", "Feb", "Value"])
        #expect(QueryRibbonCommand.unpivotColumns.stepCommand(context: context) ==
                .unpivotColumns(keep: ["Attribute", "Value"], attribute: "Attribute1", value: "Value1"))
        #expect(QueryRibbonCommand.unpivotOtherColumns.stepCommand(context: context) == .unpivotOtherColumns(keep: ["Jan", "Feb"]))
        #expect(QueryRibbonCommand.unpivotSelectedColumns.stepCommand(context: context) ==
                .unpivotSelectedColumns(["Jan", "Feb"], attribute: "Attribute1", value: "Value1"))

        let allSelected = QueryRibbonContext(selectedColumns: ["Jan", "Feb"], allColumns: ["Jan", "Feb"])
        #expect(QueryRibbonCommand.unpivotColumns.stepCommand(context: allSelected) == .unpivotColumns(keep: []))
        #expect(!QueryRibbonCommand.unpivotOtherColumns.isEnabled(context: allSelected))
        #expect(!QueryRibbonCommand.unpivotSelectedColumns.isEnabled(context: QueryRibbonContext(selectedColumns: ["Missing"], allColumns: ["Jan"])))
    }

    @Test func pivotRequiresOneAttributeAndASeparateValuesColumn() {
        let command = QueryRibbonCommand.pivot
        var context = QueryRibbonContext(selectedColumns: ["Month"], columnTypes: ["Month": .integer, "Amount": .double, "Note": .string],
                                         allColumns: ["Month", "Amount", "Note"])
        #expect(command.needsParameters)
        #expect(command.isEnabled(context: context))
        #expect(command.stepCommand(context: context) == nil)

        context.pivotValueColumn = "Amount"
        context.pivotAggregation = .countNonNull
        #expect(command.stepCommand(context: context) ==
                .pivot(attributeColumn: "Month", valueColumn: "Amount", aggregation: .countNonNull,
                       convertAttributeToText: true))

        context.pivotValueColumn = "Month"
        #expect(command.stepCommand(context: context) == nil)

        context.pivotValueColumn = "Note"
        context.pivotAggregation = .sum
        #expect(command.stepCommand(context: context) == nil)
        context.pivotAggregation = .noAggregation
        #expect(command.stepCommand(context: context) ==
                .pivot(attributeColumn: "Month", valueColumn: "Note", aggregation: .noAggregation,
                       convertAttributeToText: true))
    }

    @Test func testAddIndexColumn() {
        let from0 = QueryRibbonCommand.addIndexColumnFrom0
        let from1 = QueryRibbonCommand.addIndexColumnFrom1
        #expect(from0.tab == .addColumn && from1.tab == .addColumn)

        let ctx = QueryRibbonContext()
        #expect(from0.stepCommand(context: ctx) == .addIndexColumn(start: 0, step: 1))
        #expect(from1.stepCommand(context: ctx) == .addIndexColumn(start: 1, step: 1))
        #expect(from0.isEnabled(context: ctx))
        #expect(from1.isEnabled(context: ctx))
    }

    @Test func testAddCustomColumn() {
        let cmd = QueryRibbonCommand.addCustomColumn
        #expect(cmd.tab == .addColumn)

        // Valid
        let validCtx = QueryRibbonContext(customColumnName: "Custom", customColumnFormula: "[Qty] * 2")
        #expect(cmd.stepCommand(context: validCtx) == .addCustomColumn(name: "Custom", formula: "[Qty] * 2"))

        // Empty name -> nil
        let emptyNameCtx = QueryRibbonContext(customColumnName: "   ", customColumnFormula: "[Qty] * 2")
        #expect(cmd.stepCommand(context: emptyNameCtx) == nil)

        // Empty formula -> nil
        let emptyFormulaCtx = QueryRibbonContext(customColumnName: "Custom", customColumnFormula: "")
        #expect(cmd.stepCommand(context: emptyFormulaCtx) == nil)
    }
}
